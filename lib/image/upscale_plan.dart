/// 超分的「怎么切块、怎么拼回去」，纯算术部分。
///
/// 为什么是 128：Real-ESRGAN general-x4v3 的 ONNX 是固定形状的
/// （输入 1×3×128×128，输出 1×3×512×512）。固定形状对手机是好事——
/// 没有动态轴，算子和内存都好排；代价是大图必须切块。
library;

/// 模型输入边长。
const int kTileSize = 128;

/// 相邻块重叠的像素。重叠是为了拼缝：不重叠会看到明显的格子。
const int kTileOverlap = 16;

/// 放大倍数（模型固定 4×）。
const int kUpscaleFactor = 4;

/// 输入边长上限。再大手机上就要等太久，先缩到这个尺寸再放大。
const int kMaxInputSide = 768;

/// 每块前进的步长。
const int tileStep = kTileSize - kTileOverlap;

/// 沿一个方向要取的块起点。
///
/// 规则：从 0 开始按 [tileStep] 走，最后一块贴住末尾（`length - kTileSize`），
/// 所以末尾会多一次重叠，而不是把块伸出边界外面去补黑边——补黑边会把
/// 边缘放大成脏边。
List<int> tileStarts(int length) {
  if (length <= 0) return <int>[];
  if (length <= kTileSize) return <int>[0];
  final starts = <int>[];
  var s = 0;
  while (s + kTileSize < length) {
    starts.add(s);
    s += tileStep;
  }
  final last = length - kTileSize;
  if (starts.isEmpty || starts.last != last) starts.add(last);
  return starts;
}

/// 一张 w×h 的图要跑多少次推理。
int planTileCount(int width, int height) {
  if (width <= 0 || height <= 0) return 0;
  return tileStarts(width).length * tileStarts(height).length;
}

/// 混合用的权重（一维），长度 [kTileSize]。
///
/// 中间是 1，两侧在重叠区内线性降到接近 0；这样重叠区两边各贡献一半，
/// 接缝不会有一条亮线或暗线。
List<double> tileWeights() {
  final w = List<double>.filled(kTileSize, 1);
  for (var i = 0; i < kTileSize; i++) {
    final head = (i + 0.5) / kTileOverlap;
    final tail = (kTileSize - 0.5 - i) / kTileOverlap;
    final v = head < tail ? head : tail;
    w[i] = v < 1 ? v : 1.0;
  }
  return w;
}

/// 大图先缩到 [kMaxInputSide] 以内：返回该用的长边，输入本来就够小就原样返回。
int plannedInputSide(int width, int height) {
  final longest = width > height ? width : height;
  if (longest <= kMaxInputSide) return longest;
  return kMaxInputSide;
}

/// 缩过之后的长宽（保持比例，至少 1 像素）。
({int width, int height}) plannedInputSize(int width, int height) {
  if (width <= 0 || height <= 0) return (width: 0, height: 0);
  final longest = width > height ? width : height;
  if (longest <= kMaxInputSide) return (width: width, height: height);
  final scale = kMaxInputSide / longest;
  final w = (width * scale).round();
  final h = (height * scale).round();
  return (width: w < 1 ? 1 : w, height: h < 1 ? 1 : h);
}

/// 预计要跑多少块，给进度条用。
int planTileCountForSize(int width, int height) {
  final size = plannedInputSize(width, height);
  return planTileCount(size.width, size.height);
}
