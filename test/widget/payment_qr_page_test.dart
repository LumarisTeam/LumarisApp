import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ios_club_app/features/education/models/payment_qr_code.dart';
import 'package:ios_club_app/features/system/screen_capture_protection.dart';
import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/payment_store.dart';
import 'package:ios_club_app/ui/pages/payment_page/payment_qr_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final protectionCalls = <String>[];
  setUp(() {
    protectionCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('screen_protector'), (
          call,
        ) async {
          protectionCalls.add(call.method);
          return true;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('screen_protector'),
          null,
        );
  });
  test('should_serialize_capture_protection_when_page_is_reopened', () async {
    final protection = ScreenCaptureProtectionService();
    final firstEnable = Completer<void>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('screen_protector'), (
          call,
        ) async {
          protectionCalls.add(call.method);
          if (protectionCalls.length == 1) await firstEnable.future;
          return true;
        });

    final opening = protection.setEnabled(true);
    final closing = protection.setEnabled(false);
    final reopening = protection.setEnabled(true);
    await Future<void>.delayed(Duration.zero);
    expect(protectionCalls, ['preventScreenshotOn']);
    firstEnable.complete();
    expect(await Future.wait([opening, closing, reopening]), [
      true,
      true,
      true,
    ]);
    expect(protectionCalls, [
      'preventScreenshotOn',
      'preventScreenshotOff',
      'preventScreenshotOn',
    ]);
    await protection.setEnabled(false);
  });

  testWidgets('PaymentQrPage should refresh the code every 50 seconds', (
    tester,
  ) async {
    var fetchCount = 0;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          paymentStudentIdReaderProvider.overrideWithValue(
            () async => 'student-1',
          ),
          paymentPasswordReaderProvider.overrideWithValue(() async => 'pw'),
          paymentQrFetcherProvider.overrideWithValue((_, _) async {
            fetchCount++;
            return PaymentQrCode(
              data: Uint8List.fromList(utf8.encode('payload-$fetchCount')),
              mode: PaymentQrCode.offlineMode,
            );
          }),
        ],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const PaymentQrPage(),
        ),
      ),
    );

    // 首次加载
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(protectionCalls, ['preventScreenshotOn']);
    expect(fetchCount, 1);
    expect(find.text('50 秒后自动刷新'), findsOneWidget);
    // 支付码内容已渲染为二维码
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('返回到饭卡页面'), findsNothing);

    // 49 秒时还不应刷新
    await tester.pump(const Duration(seconds: 49));
    expect(fetchCount, 1);

    // 第 50 秒触发刷新
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(fetchCount, 2);

    // 卸载页面，取消计时器，避免测试结束时仍有 pending timer
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(protectionCalls, ['preventScreenshotOn', 'preventScreenshotOff']);
  });

  testWidgets(
    'should_hide_code_when_protection_is_pending_or_app_is_inactive',
    (tester) async {
      final ready = Completer<bool>();
      var fetchCount = 0;
      await tester.pumpWidget(
        _qrApp(
          protection: (enabled) => enabled ? ready.future : Future.value(true),
          fetch: (_, _) async {
            fetchCount++;
            return PaymentQrCode(
              data: Uint8List.fromList([1, 2, 3]),
              mode: PaymentQrCode.offlineMode,
            );
          },
        ),
      );
      await tester.pump();
      expect(fetchCount, 0);
      expect(find.byType(QrImageView), findsNothing);
      ready.complete(true);
      await tester.pump();
      await tester.pump();
      expect(find.byType(QrImageView), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.byType(QrImageView), findsNothing);
      await tester.pump(const Duration(seconds: 60));
      expect(fetchCount, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(fetchCount, 2);
      expect(find.byType(QrImageView), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );

  testWidgets('should_allow_retry_when_capture_protection_fails', (
    tester,
  ) async {
    var enableCount = 0;
    var fetchCount = 0;
    await tester.pumpWidget(
      _qrApp(
        protection: (enabled) async => !enabled || ++enableCount > 1,
        fetch: (_, _) async {
          fetchCount++;
          return PaymentQrCode(
            data: Uint8List.fromList([1, 2, 3]),
            mode: PaymentQrCode.offlineMode,
          );
        },
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(fetchCount, 0);
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('支付码获取失败，请稍后重试'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump();
    expect(fetchCount, 1);
    expect(find.byType(QrImageView), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

Widget _qrApp({
  required ScreenCaptureProtection protection,
  required PaymentQrFetcher fetch,
}) {
  return ProviderScope(
    overrides: [
      screenCaptureProtectionProvider.overrideWithValue(protection),
      paymentStudentIdReaderProvider.overrideWithValue(() async => 'student-1'),
      paymentPasswordReaderProvider.overrideWithValue(() async => 'pw'),
      paymentQrFetcherProvider.overrideWithValue(fetch),
    ],
    child: MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: const PaymentQrPage(),
    ),
  );
}
