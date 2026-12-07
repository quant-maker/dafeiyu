import 'package:feiyu/image/upscale_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('切块', () {
    test('比一块小的图只切一块', () {
      expect(tileStarts(0), isEmpty);
      expect(tileStarts(1), <int>[0]);
      expect(tileStarts(127), <int>[0]);
      expect(tileStarts(128), <int>[0]);
    });

    test('刚好一块半：最后一块贴住末尾，不超出边界', () {
      final starts = tileStarts(200);
      expect(starts, <int>[0, 200 - 128]);
      for (final s in starts) {
        expect(s, greaterThanOrEqualTo(0));
        expect(s + kTileSize, lessThanOrEqualTo(200));
      }
    });

    test('每块之间留出重叠，没有缝隙也没有重复的起点', () {
      final starts = tileStarts(768);
      expect(starts.first, 0);
      expect(starts.last, 768 - 128);
      expect(starts.toSet().length, starts.length);
      for (var i = 1; i < starts.length; i++) {
        final int gap = starts[i] - starts[i - 1];
        // 最后一块贴住末尾，所以最后一段可能小于步长，但一定不会超过
        expect(gap, lessThanOrEqualTo(tileStep));
        expect(gap, greaterThan(0));
      }
    });

    test('块数：545×768 是 5×7=35 块（和验证脚本一致）', () {
      expect(planTileCount(545, 768), 35);
    });

    test('极窄的图也算得出来', () {
      expect(tileStarts(1), <int>[0]);
      expect(planTileCount(1, 400), 1 * tileStarts(400).length);
    });
  });

  group('混合权重', () {
    final w = tileWeights();

    test('长度是一块的边长，中间恒为 1', () {
      expect(w.length, kTileSize);
      expect(w[64], 1.0);
    });

    test('两边对称，且比中间小', () {
      expect(w.first, lessThan(0.1));
      expect(w.last, lessThan(0.1));
      for (var i = 0; i < kTileSize; i++) {
        expect(w[i], closeTo(w[kTileSize - 1 - i], 1e-9));
        expect(w[i], lessThanOrEqualTo(1.0));
        expect(w[i], greaterThan(0));
      }
    });

    test('重叠区两个块加起来正好是 1（接缝不会变亮/变暗）', () {
      for (var i = 0; i < kTileOverlap; i++) {
        final int other = kTileSize - kTileOverlap + i;
        expect(w[i] + w[other], closeTo(1.0, 1e-6));
      }
    });
  });

  group('大图先缩', () {
    test('小图不缩', () {
      expect(plannedInputSize(500, 400), (width: 500, height: 400));
      expect(plannedInputSize(768, 100), (width: 768, height: 100));
    });

    test('长边缩到 768，比例不变', () {
      final s = plannedInputSize(4000, 3000);
      expect(s.width, kMaxInputSide);
      expect(s.height, 576);
      expect(s.width / s.height, closeTo(4000 / 3000, 0.01));
    });

    test('极端比例也不会出现 0 像素', () {
      final s = plannedInputSize(8000, 3);
      expect(s.width, kMaxInputSide);
      expect(s.height, greaterThanOrEqualTo(1));
    });

    test('估计的块数跟着缩放走', () {
      expect(planTileCountForSize(4000, 3000), planTileCount(768, 576));
      expect(planTileCountForSize(100, 100), 1);
    });
  });
}
