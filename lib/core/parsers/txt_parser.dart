import 'dart:convert';

import 'package:chinese_codec/chinese_codec.dart';

import '../../models/chapter.dart';

/// TXT 解码结果。
class TxtDecodeResult {
  final String text;
  final String encoding;

  const TxtDecodeResult(this.text, this.encoding);
}

/// TXT 解析结果。
class TxtParseResult {
  final BookContent content;
  final String encoding;
  final bool usedFallbackSplit;
  final String? splitNotice;

  const TxtParseResult({
    required this.content,
    required this.encoding,
    required this.usedFallbackSplit,
    this.splitNotice,
  });
}

class TxtRawChapter {
  final String title;
  final String? volumeTitle;
  final List<String> paragraphs = [];

  TxtRawChapter({required this.title, this.volumeTitle});
}

/// TXT 解析器：自动识别常见中文编码，按常见章节标题切分，找不到章节时自动分段兜底。
///
/// 设计原则：不丢内容。所有章节标题行都会成为章节标题，正文行都会完整进入某个章节；
/// 前言/序言等章节前内容会作为「开篇」保留。
class TxtParser {
  TxtParser._();

  /// 兜底分段的目标字数。
  static const int fallbackChunkSize = 3000;

  // ---------------------------------------------------------------------------
  // 编码识别
  // ---------------------------------------------------------------------------

  /// 自动识别编码并解码。支持 UTF-8、UTF-16（含/不含 BOM）、GBK/GB18030、Big5。
  static TxtDecodeResult decode(List<int> input) {
    final bytes = input;
    if (bytes.isEmpty) return const TxtDecodeResult('', 'UTF-8');

    // 1. BOM 优先
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      final text = _decodeUtf8Lenient(bytes.sublist(3));
      return TxtDecodeResult(_stripBom(text), 'UTF-8');
    }
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      return TxtDecodeResult(
        _stripBom(_decodeUtf16(bytes.sublist(2), littleEndian: true)),
        'UTF-16LE',
      );
    }
    if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      return TxtDecodeResult(
        _stripBom(_decodeUtf16(bytes.sublist(2), littleEndian: false)),
        'UTF-16BE',
      );
    }

    // 2. 无 BOM 的 UTF-16 启发式判断：英文/数字/常见标点在高位字节为 0
    final utf16 = _guessUtf16(bytes);
    if (utf16 != null) return utf16;

    // 3. 严格 UTF-8
    try {
      final text = utf8.decode(bytes);
      return TxtDecodeResult(_stripBom(text), 'UTF-8');
    } on FormatException {
      // 继续尝试中文编码
    }

    // 4. GB18030 与 Big5 严格解码，用字频打分选更可信的结果
    final gbText = tryDecode(bytes, gb18030);
    final big5Text = tryDecode(bytes, big5) ?? tryDecode(bytes, big5hkscs);

    if (gbText != null && big5Text != null) {
      final gbScore = _scoreText(gbText);
      final big5Score = _scoreText(big5Text);
      if (big5Score > gbScore) {
        return TxtDecodeResult(_stripBom(big5Text), 'Big5');
      }
      return TxtDecodeResult(_stripBom(gbText), 'GB18030');
    }
    if (gbText != null) return TxtDecodeResult(_stripBom(gbText), 'GB18030');
    if (big5Text != null) return TxtDecodeResult(_stripBom(big5Text), 'Big5');

    // 5. 都不严格合法：用宽松解码，选择替换字符更少的方案
    final gbLenient = const Gb18030Codec(allowInvalid: true).decode(bytes);
    final utf8Lenient = utf8.decode(bytes, allowMalformed: true);
    final gbBad = _countReplacement(gbLenient);
    final utfBad = _countReplacement(utf8Lenient);
    if (utfBad < gbBad) {
      return TxtDecodeResult(_stripBom(utf8Lenient), 'UTF-8（宽松）');
    }
    return TxtDecodeResult(_stripBom(gbLenient), 'GB18030（宽松）');
  }

  static String _decodeUtf8Lenient(List<int> bytes) =>
      utf8.decode(bytes, allowMalformed: true);

  static String _decodeUtf16(List<int> bytes, {required bool littleEndian}) {
    final units = <int>[];
    for (var i = 0; i + 1 < bytes.length; i += 2) {
      final lo = bytes[i];
      final hi = bytes[i + 1];
      units.add(littleEndian ? (lo | (hi << 8)) : ((lo << 8) | hi));
    }
    return String.fromCharCodes(units);
  }

  static String _stripBom(String text) {
    if (text.isNotEmpty && text.codeUnitAt(0) == 0xFEFF) {
      return text.substring(1);
    }
    return text;
  }

  static TxtDecodeResult? _guessUtf16(List<int> bytes) {
    if (bytes.length < 8 || bytes.length.isOdd) return null;
    final sampleLen = bytes.length < 1024 ? bytes.length : 1024;
    var evenZero = 0;
    var oddZero = 0;
    for (var i = 0; i < sampleLen; i++) {
      if (bytes[i] == 0) {
        if (i.isEven) {
          evenZero++;
        } else {
          oddZero++;
        }
      }
    }
    final pairs = sampleLen ~/ 2;
    if (pairs == 0) return null;
    // LE：高位字节（奇数位）大量为 0；BE：低位字节（偶数位）大量为 0
    if (oddZero > pairs * 0.3 && evenZero < pairs * 0.05) {
      return TxtDecodeResult(
        _stripBom(_decodeUtf16(bytes, littleEndian: true)),
        'UTF-16LE',
      );
    }
    if (evenZero > pairs * 0.3 && oddZero < pairs * 0.05) {
      return TxtDecodeResult(
        _stripBom(_decodeUtf16(bytes, littleEndian: false)),
        'UTF-16BE',
      );
    }
    return null;
  }

  static int _countReplacement(String text) {
    var count = 0;
    for (var i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) == 0xFFFD) count++;
    }
    return count;
  }

  static final Set<int> _commonChinese = _buildCommonChinese();

  static Set<int> _buildCommonChinese() {
    const common =
        '的一是不了人在有我他这个们中来上大为和国地到以说时要就出会可也你对生能而子那得于着'
        '下自之年过发后作里用道行所然家种事成方多经么去法学如都同现当没动面起看定天分还进'
        '好小部其些主样理心她本前开但因只从想实日军者意无力它与长把机十民第公此已工使情明'
        '性知全三又关点正业外将两高间由问很最重并物手应战向头文体政美相见被利什二等产或新'
        '己制身果加西斯月话合回特代内信表化老给世位次度门任常先海通教儿原东声提立及比员解'
        '水名真论处走义各入几口认条平系气题活尔更别打女变四神总何电数安少报才结反受目太量'
        '再感建务做接必场件计管期市直德资命山金指克许统区保至队形社便空决治展马科司五基眼'
        '书非则听白却界达光放强即像难且权思王象完设式色路记南品住告类求据程北边死张该交规'
        '万取拉格望觉术领共确传师观清今切院让识候带导争运笑飞风步改收根干造言联持组每济车'
        '亲极林服快办议往元英士证近失转夫令准布始怎呢存未远叫台单影具罗字爱击流备兵连调深'
        '商算质团集百需价花党华城石级整府离况亚请技际约示复病息究线似官火断精满支视消越器'
        '容照须九增研写称企八功吗包片史委乎查轻容易早曾除农找装广显吧李标谈吃图念六引历首'
        '医局突专费号尽另周较注语仅考落青随选列武红响虽推势参希古众构房半节土投某案黑维革'
        '划敌致陈律足态护七兴派孩验责营星够章音跟志底站严巴例防族供效续施留讲型料终答紧黄'
        '绝奇察母京段依批群项故按河米围江织害斗双境客纪采举杀攻父苏密低朝友诉止细愿千值仍'
        '男钱破网热助倒育属坐帝限船脸职速刻乐否刚威毛状率甚独球般普怕弹校苦创假久错承印晚'
        '兰试股拿脑预谁益阳若哪微尼继送急血惊伤素药适波夜省初喜卫源食险待述陆习置居劳财环'
        '排福纳欢雷警获模充负云停木游龙树疑层冷洲冲射略范竟句室异激汉村哈策演简卡罪判担州'
        '静退既衣您宗积余痛检差富灵协角占配征修皮挥胜降阶审沉坚善妈刘读超免压银买皇养伊怀'
        '执副乱抗犯追帮宣佛岁航优怪香著田铁控税份穿艺背阵草脚概恶块顿敢守酒岛托央户烈洋哥'
        '索胡款靠评版宝座释景顾弟登货互付伯慢欧换闻危忙核暗姐介坏讨丽良序升监临亮露永呼味'
        '野架域沙掉括舰鱼杂误湾吉减编楚肯测败屋跑梦散温困剑渐封救贵枪缺楼县尚毫移娘朋画班'
        '智亦耳恩短掌恐遗固席松秘谢鲁遇康虑幸均销钟诗藏赶剧票损忽巨炮旧端探湖录叶春乡附吸'
        '予礼港雨呀板庭妇归睛饭额含顺输摇招婚脱补谓督毒油疗旅泽材灭逐莫笔亡鲜词圣择寻厂睡'
        '博勒烟授诺伦岸奥唐卖俄炸载洛健堂旁宫喝借君禁阴园谋避抓荣姑孙逃牙束跳顶玉镇雪午练'
        '迫爷篇肉嘴馆遍凡础洞卷坦牛宁纸诸训私庄祖丝翻暴森塔默握戏隐熟骨访弱蒙歌店鬼软典欲'
        '萨伙遭盘爸扩盖弄雄稳忘亿刺拥徒姆杨齐赛趣曲刀床迎冰虚玩析窗醒妻透购替塞努休虎扬途'
        '侵刑绿兄迅套贸毕唯谷轮库迹尤竞街促延震弃甲伟麻川申缓潜闪售灯针哲络抵朱埃抱鼓植纯'
        '夏忍页杰筑折郑贝尊吴秀混臣雅振染盛怒舞圆搞狂措姓残秋培迷诚宽宇猛摆梅毁伸摩盟末乃'
        '悲拍丁赵硬麦蒋操耶阻订彩抽赞魔纷沿喊违妹浪汇币丰蓝殊献桌啦瓦莱援译夺汽烧距裁偏符'
        '勇触课敬哭懂墙召罚侠厅拜巧侧韩冒债曼融惯享戴童犹乘挂奖绍厚纵障讯涉彻刊丈爆乌役描'
        '洗玛患妙镜唱烦签仙彼弗症仿倾牌陷鸟轰咱菜闭奋庆撤泪茶疾缘播朗杜奶季丹狗尾仪偷奔珠'
        '虫驻孔宜艾桥淡翼恨繁寒伴叹旦愈潮粮缩罢聚径恰挑袋灰捕徐珍幕映裂泰隔启尖忠累炎暂估'
        '泛荒偿横拒忆孤鼻闹羊呆厉衡胞零穷舍码赫婆魂灾洪腿胆津俗辩胸晓劲贫仁偶辑邦恢赖圈摸'
        '仰润堆碰艇稍迟辆废净凶署壁御奉旋冬矿抬蛋晨伏吹鸡倍糊秦盾杯租骑乏隆诊奴摄丧污渡旗'
        '甘耐凭扎抢绪粗肩梁幻菲皆碎宙叔岩荡综爬荷悉蒂返井壮薄悄扫敏碍殖详迪矛霍允幅撒剩凯'
        '颗骂赏液番箱贴漫酸郎腰舒眉忧浮辛恋餐吓挺励辞艘键伍峰尺昨黎辈贯侦滑券崇扰宪绕趋慈'
        '乔阅汗枝拖墨胁插箭腊粉泥氏拔骗凤慧媒佩愤扑龄驱惜豪掩兼跃尸肃帕驶堡届欣惠册储飘桑'
        '闲惨洁踪勃宾频仇磨递邪撞拟滚奏巡颜剂绩贡疯坡瞧截燃焦殿伪柳锁逼颇昏劝呈搜勤戒驾漂'
        '饮曹朵仔柔盔谱琴咬籍怖牲匹辩'
        '這裡個們來為國時說會對與開關過發後還進現當沒動從機點種實樣長車書愛聽聲學親看見覺'
        '讓認話語請讀寫紙張邊遠運氣風雲電飛龍鳥魚蟲車馬門問間聞陽陰東南西北萬億歲華麗廣場'
        '錢買賣貴賤輕重難易鄉鎮縣區班級導師訓練習慣學習問題答案錯誤認識關係聯繫網絡資訊數據'
        '處理設計計畫實際應用軟體硬體檔案資料夾開始結束繼續前進後退確認取消選擇項目內容頁碼'
        '章節標題作者版權閱讀書籍故事內容簡介目錄標籤分組書架進度時間記錄備份匯入匯出恢復清空'
        '帳號暱稱頭像設定主題顏色背景字型排版單詞句子段落翻譯繁體簡體';
    return common.runes.toSet();
  }

  static double _scoreText(String text) {
    final limit = text.length > 30000 ? 30000 : text.length;
    var score = 0.0;
    for (var i = 0; i < limit; i++) {
      final c = text.codeUnitAt(i);
      if (c == 0xFFFD) {
        score -= 20;
      } else if (c == 0x0A || c == 0x0D || c == 0x09) {
        score += 0.1;
      } else if (c < 0x20) {
        score -= 8;
      } else if (c < 0x7F) {
        score += 0.3;
      } else if (c >= 0x4E00 && c <= 0x9FFF) {
        score += _commonChinese.contains(c) ? 3.0 : 0.6;
      } else if (c >= 0x3000 && c <= 0x303F) {
        score += 2.0;
      } else if (c >= 0xFF00 && c <= 0xFFEF) {
        score += 1.0;
      } else if (c >= 0xE000 && c <= 0xF8FF) {
        score -= 5;
      } else {
        score += 0.1;
      }
    }
    return score;
  }

  // ---------------------------------------------------------------------------
  // 章节识别
  // ---------------------------------------------------------------------------

  static const String _num = r'[0-9０-９零〇一二三四五六七八九十百千万两]+';

  /// 「第 X 章 / 回 / 节 / 话 / 集 / 篇」以及常见的序章、番外等。
  static final RegExp _chapterTitleRe = RegExp(
    '^(?:正文\\s*)?第\\s*$_num\\s*[章回节话集篇](?:[\\s、，,.．：:\\-—·].*)?\$'
    r'|^(?:序章|序言|楔子|引子|前言|尾声|后记|终章|番外|外传|完本感言|上架感言)(?:[\s、，,.．：:\-—·].*)?$'
    r'|^Chapter\s+[0-9IVXLCDM]+(?:\s*[:.\-].*)?$',
    caseSensitive: false,
  );

  /// 分卷标题：「第 X 卷 / 部」「卷 X」等。
  static final RegExp _volumeTitleRe = RegExp(
    '^(?:正文\\s*)?第\\s*$_num\\s*[卷部](?:[\\s、，,.．：:\\-—·].*)?\$'
    '|^卷\\s*$_num(?:[\\s、，,.．：:\\-—·].*)?\$',
  );

  static bool _looksLikeTitle(String line, {required bool volume}) {
    if (line.isEmpty) return false;
    if (line.length > (volume ? 40 : 50)) return false;
    if (line.contains('。')) return false;
    // 以句子标点结尾的多半是正文句子（保留疑问/感叹语气较少见，但标题里常有书名号/引号）
    final last = line[line.length - 1];
    if (last == '，' || last == ',' || last == '、' || last == '；' || last == ';') {
      return false;
    }
    return true;
  }

  static bool isChapterTitleLine(String rawLine) {
    final line = rawLine.trim();
    if (line.isEmpty) return false;
    if (_volumeTitleRe.hasMatch(line)) return false;
    if (!_looksLikeTitle(line, volume: false)) return false;
    return _chapterTitleRe.hasMatch(line);
  }

  static bool isVolumeTitleLine(String rawLine) {
    final line = rawLine.trim();
    if (line.isEmpty) return false;
    if (!_looksLikeTitle(line, volume: true)) return false;
    return _volumeTitleRe.hasMatch(line);
  }

  static String _normalizeTitle(String line) =>
      line.trim().replaceAll(RegExp(r'\s+'), ' ');

  // ---------------------------------------------------------------------------
  // 解析入口
  // ---------------------------------------------------------------------------

  /// 解析 TXT 字节，返回章节内容。
  static TxtParseResult parse(List<int> bytes, {String? fallbackTitle}) {
    final decoded = decode(bytes);
    final normalized = decoded.text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (normalized.trim().isEmpty) {
      throw const FormatException('文件内容为空，无法导入。');
    }

    final split = splitChapters(normalized);
    var usedFallback = false;
    List<TxtRawChapter> rawChapters = split.chapters;
    String? notice;

    if (rawChapters.isEmpty) {
      usedFallback = true;
      rawChapters = _fallbackChunk(normalized);
    }

    final chapters = <Chapter>[];
    for (final raw in rawChapters) {
      final blocks = <ContentBlock>[];
      for (final p in raw.paragraphs) {
        final text = p.trim();
        if (text.isEmpty) continue;
        blocks.add(ContentBlock.text(text, kind: BlockKind.paragraph, firstLineIndent: true));
      }
      chapters.add(Chapter(
        title: raw.title,
        volumeTitle: raw.volumeTitle,
        blocks: blocks,
      ));
    }

    if (chapters.isEmpty) {
      // 极端情况：只有章节标题、没有正文。保留标题，保证有内容可展示。
      chapters.add(Chapter(
        title: fallbackTitle?.trim().isNotEmpty == true ? fallbackTitle!.trim() : '正文',
        blocks: const [],
      ));
    }
    if (usedFallback) {
      notice = '未识别到章节标题，已按每约 $fallbackChunkSize 字自动分段，内容完整保留。';
    }
    return TxtParseResult(
      content: BookContent(chapters: chapters, splitNotice: notice),
      encoding: decoded.encoding,
      usedFallbackSplit: usedFallback,
      splitNotice: notice,
    );
  }

  /// 按行切分章节。返回的章节可能为空列表（表示没有识别到章节）。
  static ({List<TxtRawChapter> chapters, List<String> preface}) splitChapters(String text) {
    final chapters = <TxtRawChapter>[];
    final preface = <String>[];
    TxtRawChapter? current;
    String? currentVolume;
    String? pendingVolume;

    void flush() {
      final c = current;
      if (c == null) return;
      if (c.paragraphs.isNotEmpty || chapters.isEmpty) {
        chapters.add(c);
      } else {
        // 空章节：仅当它带有正文之外的标题时也保留，避免空章节标题丢失。
        chapters.add(c);
      }
      current = null;
    }

    final lines = text.split('\n');
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (isVolumeTitleLine(line)) {
        flush();
        if (pendingVolume != null) {
          // 连续两个分卷标题：前一个没有正文也没有章节，忽略它（标题无内容可保留）。
          currentVolume = pendingVolume;
        }
        pendingVolume = _normalizeTitle(line);
        continue;
      }

      if (isChapterTitleLine(line)) {
        flush();
        final volume = pendingVolume ?? currentVolume;
        if (pendingVolume != null) {
          currentVolume = pendingVolume;
          pendingVolume = null;
        }
        current = TxtRawChapter(title: _normalizeTitle(line), volumeTitle: volume);
        continue;
      }

      // 正文行
      if (current == null) {
        if (pendingVolume != null) {
          // 分卷标题后直接是正文（没有章标题）：以分卷名作为章节标题，内容保留。
          currentVolume = pendingVolume;
          current = TxtRawChapter(title: pendingVolume, volumeTitle: pendingVolume);
          pendingVolume = null;
        } else {
          preface.add(line);
          continue;
        }
      }
      current!.paragraphs.add(line);
    }
    flush();

    if (chapters.isNotEmpty && preface.isNotEmpty) {
      final first = TxtRawChapter(title: '开篇', volumeTitle: null);
      first.paragraphs.addAll(preface);
      chapters.insert(0, first);
    }
    return (chapters: chapters, preface: preface);
  }

  /// 没有章节标题时的可靠兜底：按段落累计字数分块，不丢任何正文。
  static List<TxtRawChapter> _fallbackChunk(String text) {
    final paragraphs = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList(growable: false);
    if (paragraphs.isEmpty) return [];
    final result = <TxtRawChapter>[];
    var current = TxtRawChapter(title: '第 ${result.length + 1} 部分');
    var count = 0;
    for (final p in paragraphs) {
      if (count > 0 && count + p.length > fallbackChunkSize) {
        result.add(current);
        current = TxtRawChapter(title: '第 ${result.length + 1} 部分');
        count = 0;
      }
      current.paragraphs.add(p);
      count += p.length;
    }
    if (current.paragraphs.isNotEmpty) result.add(current);
    return result;
  }
}

