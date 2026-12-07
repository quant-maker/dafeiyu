/// 本机 TTS 引擎的「型号」这一层：纯数据，好测，也不碰平台 API。
///
/// 为什么不接 F5-TTS 本体：PyTorch/CUDA 跑不了手机、权重 600 MB、
/// 而且预训练权重是 CC-BY-NC。ZipVoice 是同一支 flow-matching 的
/// 蒸馏 int8 版，sherpa-onnx 已经支持，我们本来就在用这套运行时。
library;

/// Kokoro int8 multi-lang：103 个音色、中英双语，Apache-2.0，慢但稳。
const String kTtsModelKokoro = 'kokoro';

/// ZipVoice distill int8：零样本克隆，给一段参考音就能用那个音色。
/// 权重来自 Emilia 数据集，社区对它的商用授权没有明说——只当自用，
/// 别打进分发包。
const String kTtsModelZipVoice = 'zipvoice';

/// 让参考音读的一句固定话。用固定句子就不用用户再打一遍逐字稿，
/// 而 ZipVoice 要求 reference-text 和参考音逐字一致，错了音色会明显变差。
const String kZipVoiceRefSentence = '今天天气不错，我们出去走走吧。';

/// 参考音太短学不准，太长又没人愿意录。
const Duration kRefAudioMin = Duration(seconds: 3);
const Duration kRefAudioMax = Duration(seconds: 15);

/// 默认录多久：够 ZipVoice 学到音色，又不至于让人等。
const Duration kRefAudioDefault = Duration(seconds: 8);

/// 旧设置里可能写着别的值（比如空的），一律落到 Kokoro。
String normalizeTtsModel(String? raw) {
  final String v = (raw ?? '').trim().toLowerCase();
  if (v == kTtsModelZipVoice) return kTtsModelZipVoice;
  return kTtsModelKokoro;
}

String ttsModelLabel(String model) => switch (normalizeTtsModel(model)) {
      kTtsModelZipVoice => 'ZipVoice 克隆（最像人、要录参考音）',
      _ => 'Kokoro（自然、八个中文音色）',
    };

/// 设置页里那句说明。授权这件事写在用户能看到的地方，别只写在代码注释里。
String ttsModelNote(String model) => switch (normalizeTtsModel(model)) {
      kTtsModelZipVoice =>
        '下载后在手机上离线合成，用你录的那段音色说话。'
            '权重来自 Emilia 数据集，授权没写清能不能商用——自己用没问题，别放进公开发布的安装包。',
      _ => 'Kokoro-82M int8 多语版，Apache-2.0，训练好、音色多；'
          '缺点是慢，长句子要等一会儿（通话建议用系统语音或 ZipVoice）。',
    };

/// 近似下载体积（字节），界面上算「约 N MB」用。
int ttsModelApproxBytes(String model) => switch (normalizeTtsModel(model)) {
      // ZipVoice：int8 主模型约 104 MB + vocos_24khz 声码器约 25 MB。
      kTtsModelZipVoice => 135 * 1024 * 1024,
      // Kokoro：int8 多语版整包约 209 MB（含 374 个文件的音色/词典）。
      _ => 209 * 1024 * 1024,
    };

/// 参考音是否够长。
bool refAudioLongEnough(Duration d) => d >= kRefAudioMin && d <= kRefAudioMax;
