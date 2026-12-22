/// TTS（语音朗读）预留数据结构。
///
/// 本期不实现朗读功能、界面也不提供入口；这里先把接口与数据模型定下来，
/// 后续接入在线/本地 TTS 和「AI 切分说话人 1/2/3、多人朗读」时直接复用。
///
/// 数据流：章节（Chapter）→ 句子（SpeechSentence）→ 说话人标注（speakerId）
/// → 按说话人分配音色（voiceAssignments）→ 按顺序交给 TtsProvider 朗读。
library;

/// TTS 引擎类型：在线 / 本地。
enum TtsEngineKind { online, local }

/// 朗读状态。
enum TtsPlaybackState {
  idle,
  loading,
  playing,
  paused,
  stopped,
  error,
}

/// 一个可选的音色。
class TtsVoice {
  final String id;
  final String name;
  final String engineId;
  final String language;

  /// 性别/风格描述，例如「女声」「男声」「新闻」等（可为空）。
  final String? style;

  const TtsVoice({
    required this.id,
    required this.name,
    required this.engineId,
    required this.language,
    this.style,
  });
}

/// 朗读参数（语速/音调/音量/音色）。语速 0.5~2.0，音调 0.5~2.0，音量 0~1。
class TtsSynthesisConfig {
  final String? voiceId;
  final double rate;
  final double pitch;
  final double volume;

  const TtsSynthesisConfig({
    this.voiceId,
    this.rate = 1.0,
    this.pitch = 1.0,
    this.volume = 1.0,
  });

  TtsSynthesisConfig copyWith({
    String? voiceId,
    double? rate,
    double? pitch,
    double? volume,
  }) {
    return TtsSynthesisConfig(
      voiceId: voiceId ?? this.voiceId,
      rate: (rate ?? this.rate).clamp(0.5, 2.0),
      pitch: (pitch ?? this.pitch).clamp(0.5, 2.0),
      volume: (volume ?? this.volume).clamp(0.0, 1.0),
    );
  }

  Map<String, dynamic> toJson() => {
        if (voiceId != null) 'voiceId': voiceId,
        'rate': rate,
        'pitch': pitch,
        'volume': volume,
      };
}

/// 句子级朗读片段（章节 → 句子）。
class SpeechSentence {
  final String text;

  /// 在章节纯文本中的起止偏移（供后续高亮/定位使用）。
  final int startOffset;
  final int endOffset;

  /// 说话人编号（如 "1"、"2"、"3"），未标注为 null。
  final String? speakerId;

  /// 该句使用的音色 id；null 时使用默认音色。
  final String? voiceId;

  const SpeechSentence({
    required this.text,
    required this.startOffset,
    required this.endOffset,
    this.speakerId,
    this.voiceId,
  });

  SpeechSentence copyWith({String? speakerId, String? voiceId}) {
    return SpeechSentence(
      text: text,
      startOffset: startOffset,
      endOffset: endOffset,
      speakerId: speakerId ?? this.speakerId,
      voiceId: voiceId ?? this.voiceId,
    );
  }

  Map<String, dynamic> toJson() => {
        'text': text,
        'startOffset': startOffset,
        'endOffset': endOffset,
        if (speakerId != null) 'speakerId': speakerId,
        if (voiceId != null) 'voiceId': voiceId,
      };

  factory SpeechSentence.fromJson(Map<String, dynamic> json) => SpeechSentence(
        text: json['text'] as String? ?? '',
        startOffset: (json['startOffset'] as num?)?.toInt() ?? 0,
        endOffset: (json['endOffset'] as num?)?.toInt() ?? 0,
        speakerId: json['speakerId'] as String?,
        voiceId: json['voiceId'] as String?,
      );
}

/// 一章节的朗读脚本：句子列表 + 说话人→音色 分配表。
class ChapterSpeechScript {
  final int chapterIndex;
  final String chapterTitle;
  final List<SpeechSentence> sentences;

  /// 说话人编号 → 音色 id；例如 {"1": "female_01", "2": "male_02"}。
  final Map<String, String> speakerVoiceMap;

  const ChapterSpeechScript({
    required this.chapterIndex,
    required this.chapterTitle,
    required this.sentences,
    this.speakerVoiceMap = const {},
  });

  /// 给某一句应用说话人分配的音色。
  SpeechSentence resolveVoice(SpeechSentence sentence) {
    final speaker = sentence.speakerId;
    if (speaker == null) return sentence;
    final voice = speakerVoiceMap[speaker];
    if (voice == null) return sentence;
    return sentence.copyWith(voiceId: voice);
  }
}
