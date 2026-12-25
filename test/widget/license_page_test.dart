import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/l10n/app_localizations_zh.dart';
import 'package:ios_club_app/ui/components/loading_state_view.dart';
import 'package:ios_club_app/ui/pages/license_page/license_page.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:material_ui/material_ui.dart' hide LicensePage;

const String _assetChannel = 'flutter/assets';
const Size _phoneSize = Size(390, 844);

void main() {
  final AppLocalizations l10n = AppLocalizationsZh();

  /// 拦截 LICENSE 资源读取；[load] 返回 null 表示资源缺失。
  void mockLicense(WidgetTester tester, Future<String?> Function() load) {
    final messenger = tester.binding.defaultBinaryMessenger;
    // rootBundle 会缓存字符串，避免用例之间互相影响。
    rootBundle.evict('LICENSE');
    messenger.setMockMessageHandler(_assetChannel, (message) async {
      final String key = utf8.decode(
        message!.buffer.asUint8List(
          message.offsetInBytes,
          message.lengthInBytes,
        ),
      );
      if (key != 'LICENSE') return null;
      final String? text = await load();
      return text == null ? null : ByteData.sublistView(utf8.encode(text));
    });
    addTearDown(() {
      messenger.setMockMessageHandler(_assetChannel, null);
      rootBundle.evict('LICENSE');
    });
  }

  Future<void> pumpFrames(WidgetTester tester) async {
    for (int i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    EdgeInsets padding = const EdgeInsets.only(top: 47, bottom: 34),
  }) async {
    tester.view.physicalSize = _phoneSize;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        theme: McThemeData.materialTheme(McColors.light),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: MediaQuery(
          data: MediaQueryData(size: _phoneSize, padding: padding),
          child: const LicensePage(),
        ),
      ),
    );
    await pumpFrames(tester);
  }

  testWidgets('should_show_loading_then_selectable_text_when_license_loads', (
    tester,
  ) async {
    final Completer<String?> completer = Completer<String?>();
    mockLicense(tester, () => completer.future);

    await pumpPage(tester);

    expect(find.byType(McPageScaffold), findsOneWidget);
    expect(find.byType(McFrostedBar), findsOneWidget);
    expect(find.text(l10n.openSourceLicense), findsOneWidget);
    expect(find.byType(LoadingStateView), findsOneWidget);
    expect(find.text(l10n.licenseLoading), findsOneWidget);
    expect(find.text(l10n.licenseLoadingSubtitle), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);

    completer.complete('Test License');
    await pumpFrames(tester);

    expect(find.byType(LoadingStateView), findsNothing);
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).data,
      'Test License',
    );
  });

  testWidgets('should_show_error_text_when_license_is_unavailable', (
    tester,
  ) async {
    mockLicense(tester, () async => null);

    await pumpPage(tester);

    expect(find.byType(LoadingStateView), findsNothing);
    expect(
      tester.widget<SelectableText>(find.byType(SelectableText)).data,
      l10n.licenseLoadFailed,
    );
  });

  testWidgets('should_apply_safe_padding_once_when_license_is_scrolled', (
    tester,
  ) async {
    mockLicense(
      tester,
      () async => List<String>.generate(200, (i) => 'Line $i').join('\n'),
    );

    await pumpPage(tester, padding: const EdgeInsets.fromLTRB(10, 47, 12, 34));

    // 只有一层页面滚动容器，且内容区一直延伸到屏幕底边。
    final Finder scrollView = find.byType(SingleChildScrollView);
    expect(scrollView, findsOneWidget);
    expect(tester.getRect(scrollView).top, 0);
    expect(tester.getRect(scrollView).bottom, _phoneSize.height);
    expect(
      tester.widget<SingleChildScrollView>(scrollView).padding,
      const EdgeInsets.fromLTRB(
        10 + 16,
        47 + kToolbarHeight + 16,
        12 + 16,
        34 + 16,
      ),
    );

    final Finder text = find.byType(SelectableText);
    expect(
      tester.getTopLeft(text),
      const Offset(10 + 16, 47 + kToolbarHeight + 16),
    );

    final ScrollPosition position = tester
        .state<ScrollableState>(
          find
              .descendant(of: scrollView, matching: find.byType(Scrollable))
              .first,
        )
        .position;
    expect(position.maxScrollExtent, greaterThan(0));
    position.jumpTo(position.maxScrollExtent);
    await tester.pump();

    expect(
      tester.getRect(text).bottom,
      moreOrLessEquals(_phoneSize.height - 34 - 16, epsilon: 0.1),
    );
  });
}
