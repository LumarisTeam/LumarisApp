// Run with flutter test tool/preview/campus_service_tile_preview_test.dart.
// Renders the production component with sample data; no network or credentials.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ios_club_app/ui/components/tiles/campus_service_tile.dart';

void main() {
  setUpAll(() async {
    await (FontLoader('packages/cupertino_icons/CupertinoIcons')..addFont(
          rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf'),
        ))
        .load();
    final File font = File('/System/Library/Fonts/Hiragino Sans GB.ttc');
    if (font.existsSync()) {
      await (FontLoader('Preview CJK')..addFont(
            Future.value(ByteData.sublistView(font.readAsBytesSync())),
          ))
          .load();
    }
  });
  for (final bool dark in [false, true]) {
    testWidgets('render ${dark ? 'dark' : 'light'} tiles', (tester) async {
      debugDisableShadows = false;
      tester.view.physicalSize = const Size(393, 500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      final colors = dark ? McColors.dark : McColors.light;
      await tester.pumpWidget(
        MaterialApp(
          theme: McThemeData.materialTheme(colors, fontFamily: 'Preview CJK'),
          home: RepaintBoundary(
            key: key,
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 16),
                    const Text(
                      '快捷功能',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 20),
                    GridView.count(
                      shrinkWrap: true,
                      crossAxisCount: 2,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      children: [
                        CampusServiceTile(
                          title: '电费',
                          icon: CupertinoIcons.bolt_fill,
                          accentColor: colors.secondaryLabel,
                          content: '暂无数据',
                          onTap: () {},
                        ),
                        CampusServiceTile(
                          title: '校车',
                          icon: CupertinoIcons.bus,
                          accentColor: colors.success,
                          content: '今天没有车了',
                          onTap: () {},
                        ),
                        CampusServiceTile(
                          title: '当前余额',
                          icon: CupertinoIcons.money_yen_circle_fill,
                          accentColor: colors.warning,
                          content: '¥45.16',
                          isMetric: true,
                          onTap: () {},
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final ui.Image image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File(
          'build/design/campus_tiles_${dark ? 'dark' : 'light'}.png',
        );
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
      debugDisableShadows = true;
    });
  }
}
