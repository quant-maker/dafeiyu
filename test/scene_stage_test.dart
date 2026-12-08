import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moss/scene/scene_stage.dart';

void main() {
  testWidgets('默认铺的是新做的那张雨夜玻璃', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SceneStage(mood: SceneMood.idle, child: SizedBox.expand()),
      ),
    );
    // 背景图是异步从包里读的，等它落位
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final Iterable<Image> images = tester.widgetList<Image>(find.byType(Image));
    final List<String> assets = images
        .map((Image i) => i.image)
        .whereType<AssetImage>()
        .map((AssetImage a) => a.assetName)
        .toList();
    expect(assets, contains('assets/scene/room-glass.webp'));
  });

  testWidgets('有生成图时优先用它，不去找 assets', (WidgetTester tester) async {
    final Uint8List png = Uint8List.fromList(<int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: SceneStage(
          mood: SceneMood.idle,
          imageBytes: png,
          child: const SizedBox.expand(),
        ),
      ),
    );
    await tester.pump();

    final Iterable<Image> images = tester.widgetList<Image>(find.byType(Image));
    expect(images.any((Image i) => i.image is MemoryImage), isTrue);
  });
}
