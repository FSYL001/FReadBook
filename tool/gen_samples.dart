// 生成演示用的示例文件（TXT UTF-8 / TXT GBK / EPUB）。
// 用法：在项目根目录执行 `dart run tool/gen_samples.dart`
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:chinese_codec/chinese_codec.dart';

List<String> _paragraphs(String theme, int count) {
  final list = <String>[];
  for (var i = 1; i <= count; i++) {
    list.add('$theme第$i段。窗外的风从山海之间吹来，灯火一盏一盏亮起，他把书翻到下一页，心里却还停留在刚才那句话上。'
        '“走吧，去看看更远的地方。”她轻声说道（Hello, Reader $i）。');
  }
  return list;
}

String _buildTxt() {
  final b = StringBuffer();
  b.writeln('内容简介：这是一本用于测试阅读器功能的示例小说。');
  b.writeln('作者：示例作者');
  b.writeln();
  b.writeln('序章 启程');
  b.writeln('　　这是序章的第一段文字，用来验证「开篇」内容的保留。');
  b.writeln('　　这是序章的第二段文字。');
  b.writeln();
  b.writeln('第一卷 上山');
  b.writeln('第一章 初遇');
  for (final p in _paragraphs('初遇', 8)) {
    b.writeln('　　$p');
  }
  b.writeln('第二章 夜谈');
  for (final p in _paragraphs('夜谈', 46)) {
    b.writeln('　　$p');
  }
  b.writeln('第二章 告白'); // 重复章号：用于测试目录与搜索
  for (final p in _paragraphs('告白', 10)) {
    b.writeln('　　$p');
  }
  b.writeln();
  b.writeln('第二卷 风云');
  b.writeln('第三章 远行');
  for (final p in _paragraphs('远行', 12)) {
    b.writeln('　　$p');
  }
  b.writeln('番外 后日谈');
  for (final p in _paragraphs('番外', 4)) {
    b.writeln('　　$p');
  }
  return b.toString();
}

void _writeExamples() {
  final dir = Directory('samples');
  dir.createSync(recursive: true);
  final txt = _buildTxt();
  File('${dir.path}/示例小说-UTF8.txt').writeAsStringSync(txt, encoding: utf8);
  File('${dir.path}/示例小说-GBK.txt').writeAsBytesSync(gbk.encode(txt));
  stdout.writeln('已生成 TXT 示例：${dir.path}/示例小说-UTF8.txt、示例小说-GBK.txt');
}

Uint8List _buildEpub() {
  final archive = Archive();
  final cover = File('assets/icon/app_icon.png').readAsBytesSync();
  void addText(String name, String content) {
    archive.add(ArchiveFile.bytes(name, utf8.encode(content)));
  }

  addText('mimetype', 'application/epub+zip');
  addText(
    'META-INF/container.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
        '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
        '<rootfiles><rootfile full-path="OEBPS/content.opf" '
        'media-type="application/oebps-package+xml"/></rootfiles></container>',
  );
  archive.add(ArchiveFile.bytes('OEBPS/images/cover.png', cover));
  archive.add(ArchiveFile.bytes('OEBPS/images/illust.png', cover));
  addText(
    'OEBPS/styles/style.css',
    'body { font-family: serif; line-height: 2; } .note { color: gray; }',
  );
  String page(String title, String body) =>
      '<?xml version="1.0" encoding="utf-8"?>'
      '<html xmlns="http://www.w3.org/1999/xhtml"><head><title>$title</title>'
      '<link rel="stylesheet" type="text/css" href="../styles/style.css"/></head>'
      '<body>$body</body></html>';

  final ch1 = StringBuffer('<h1>第一章 星港</h1>');
  ch1.write('<p>这是<strong>星港</strong>的清晨，也是故事开始的地方。</p>');
  ch1.write('<p>远处传来汽笛声，他说：<em>“该出发了。”</em></p>');
  for (final p in _paragraphs('星港', 6)) {
    ch1.write('<p>$p</p>');
  }
  ch1.write('<blockquote><p>这是一段引用：星光不问赶路人，时光不负有心人。</p></blockquote>');

  final ch2 = StringBuffer('<h1>第二章 回声</h1>');
  for (final p in _paragraphs('回声', 30)) {
    ch2.write('<p>$p</p>');
  }
  ch2.write('<p><img src="../images/illust.png" alt="插图"/></p>');
  ch2.write('<p>插图之后的一段正文，用来确认图片与前后文字顺序正确。</p>');

  final ch3 = StringBuffer('<h1>第三章 远行</h1>');
  for (final p in _paragraphs('远行', 8)) {
    ch3.write('<p>$p</p>');
  }
  ch3.write('<p>——全书完——</p>');

  addText('OEBPS/text/ch1.xhtml', page('第一章 星港', ch1.toString()));
  addText('OEBPS/text/ch2.xhtml', page('第二章 回声', ch2.toString()));
  addText('OEBPS/text/ch3.xhtml', page('第三章 远行', ch3.toString()));
  addText(
    'OEBPS/nav.xhtml',
    '<?xml version="1.0" encoding="utf-8"?>'
        '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">'
        '<head><title>目录</title></head><body><nav epub:type="toc"><ol>'
        '<li><span>上卷 启程</span><ol>'
        '<li><a href="text/ch1.xhtml">第一章 星港</a></li>'
        '<li><a href="text/ch2.xhtml">第二章 回声</a></li>'
        '</ol></li>'
        '<li><a href="text/ch3.xhtml">第三章 远行</a></li>'
        '</ol></nav></body></html>',
  );
  addText(
    'OEBPS/content.opf',
    '<?xml version="1.0" encoding="utf-8"?>'
        '<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="bookid">'
        '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
        '<dc:identifier id="bookid">urn:uuid:freadbook-sample</dc:identifier>'
        '<dc:title>星海拾遗</dc:title>'
        '<dc:creator>示例作者</dc:creator>'
        '<dc:language>zh-CN</dc:language>'
        '<dc:description>一本用于测试 EPUB 排版的示例书：包含封面、目录、分卷、图片、粗体、斜体与引用。</dc:description>'
        '<meta name="cover" content="cover"/>'
        '</metadata>'
        '<manifest>'
        '<item id="cover" href="images/cover.png" media-type="image/png" properties="cover-image"/>'
        '<item id="illust" href="images/illust.png" media-type="image/png"/>'
        '<item id="css" href="styles/style.css" media-type="text/css"/>'
        '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>'
        '<item id="ch1" href="text/ch1.xhtml" media-type="application/xhtml+xml"/>'
        '<item id="ch2" href="text/ch2.xhtml" media-type="application/xhtml+xml"/>'
        '<item id="ch3" href="text/ch3.xhtml" media-type="application/xhtml+xml"/>'
        '</manifest>'
        '<spine><itemref idref="ch1"/><itemref idref="ch2"/><itemref idref="ch3"/></spine>'
        '</package>',
  );
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  _writeExamples();
  final epub = _buildEpub();
  File('samples/示例小说-星海拾遗.epub').writeAsBytesSync(epub);
  stdout.writeln('已生成 EPUB 示例：samples/示例小说-星海拾遗.epub（${epub.length} 字节）');
}
