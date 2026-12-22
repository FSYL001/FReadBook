import '../../models/tts_models.dart';

/// 朗读事件（供后续 UI 显示朗读状态/高亮当前句）。
class TtsPlaybackEvent {
  final TtsPlaybackState state;
  final int? sentenceIndex;
  final String? message;

  const TtsPlaybackEvent(this.state, {this.sentenceIndex, this.message});
}

/// TTS 抽象接口：在线与本地实现共用。
///
/// TODO(TTS): 后续接入时实现 [OnlineTtsProvider] / [LocalTtsProvider]，
/// 并在阅读页加入听书入口（本期界面不提供入口）。
abstract class TtsProvider {
  String get id;
  String get displayName;
  TtsEngineKind get kind;

  TtsPlaybackState get state;

  /// 是否支持在无网络时使用。
  bool get offline;

  TtsPlaybackEventStream get events;

  /// 初始化引擎（检查权限、加载本地模型或准备在线连接）。
  Future<void> initialize();

  /// 获取可用音色列表。
  Future<List<TtsVoice>> listVoices();

  /// 更新朗读参数（语速、音调、音量、音色）。
  Future<void> updateConfig(TtsSynthesisConfig config);

  /// 朗读一段文本。
  Future<void> speak(String text, {TtsSynthesisConfig? config});

  /// 按章节脚本朗读（多说话人时按句切换音色）。
  Future<void> speakScript(ChapterSpeechScript script);

  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();
}

/// 简单的事件流接口，避免抽象层依赖具体 Stream 实现细节。
abstract class TtsPlaybackEventStream {
  Stream<TtsPlaybackEvent> get stream;
}

/// 在线 TTS 扩展点。
///
/// TODO(TTS): 接入时在此实现请求签名、鉴权、音频流缓存与断线重试；
/// 导出/导入数据里不需要保存任何在线密钥，由设置页单独保存。
abstract class OnlineTtsProvider implements TtsProvider {
  @override
  TtsEngineKind get kind => TtsEngineKind.online;

  @override
  bool get offline => false;
}

/// 本地 TTS 扩展点。
///
/// TODO(TTS): Android 可用系统 TextToSpeech，Windows 可用 SAPI / OneCore；
/// 打包离线音色或下载语音包时注意存储空间与许可。
abstract class LocalTtsProvider implements TtsProvider {
  @override
  TtsEngineKind get kind => TtsEngineKind.local;

  @override
  bool get offline => true;
}

/// 朗读控制器：管理播放队列、当前句、语速/音色和多说话人分配。
///
/// TODO(TTS): 接入时实现队列推进（句子→下一句→下一章）、暂停/恢复/停止、
/// 与阅读页的「正在朗读」状态同步；目前仅保留结构。
class TtsController {
  TtsProvider? _provider;
  ChapterSpeechScript? _script;
  int _sentenceIndex = 0;
  TtsPlaybackState _state = TtsPlaybackState.idle;
  TtsSynthesisConfig _config = const TtsSynthesisConfig();

  TtsProvider? get provider => _provider;
  ChapterSpeechScript? get script => _script;
  int get sentenceIndex => _sentenceIndex;
  TtsPlaybackState get state => _state;
  TtsSynthesisConfig get config => _config;

  void attachProvider(TtsProvider provider) {
    _provider = provider;
  }

  void setConfig(TtsSynthesisConfig config) {
    _config = config;
  }

  /// 加载章节脚本（将章节纯文本切句、标注说话人后传入）。
  void loadScript(ChapterSpeechScript script) {
    _script = script;
    _sentenceIndex = 0;
    _state = TtsPlaybackState.idle;
  }

  // TODO(TTS): 实现 play / pause / resume / stop / nextSentence，
  // 并按 script.speakerVoiceMap 为不同说话人切换音色。
  // 例如：
  // Future<void> play() async {
  //   final provider = _provider;
  //   final script = _script;
  //   if (provider == null || script == null) return;
  //   await provider.initialize();
  //   await provider.speakScript(script);
  // }
}
