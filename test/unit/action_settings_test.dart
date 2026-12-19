import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/actions/action_executor.dart';
import 'package:ios_club_app/features/actions/action_settings.dart';
import 'package:ios_club_app/features/actions/app_action.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/features/actions/school_actions.dart';
import 'package:ios_club_app/features/education/models/link_model.dart';
import 'package:ios_club_app/l10n/app_localizations_zh.dart';
import 'package:ios_club_app/ui/pages/home_page/tiles_widget.dart';

void main() {
  const settings = ActionSettings('school', 'account', {});
  final actions = {for (final action in builtInActions) action.id: action};
  final payment = actions['payment']!;
  final qr = actions['payment.qrcode']!;

  test('should_offer_empty_classroom_only_when_school_is_supported', () {
    final action = actions['emptyClassroom']!;
    final school = School.fallbackList.first;
    final other = School(
      code: 'OTHER',
      name: 'Other school',
      website: 'https://example.edu',
      features: school.features,
      enabled: true,
      createdAt: school.createdAt,
      updatedAt: school.updatedAt,
    );

    expect(action.title(AppLocalizationsZh()), '空教室查询');
    expect(action.route, AppRoutes.emptyClassroom);
    expect(action.login, isTrue);
    expect(action.supported(school), isTrue);
    expect(action.supported(other), isFalse);
    expect(action.supported(null), isFalse);
  });

  test('should_offer_a_registered_action_when_copying_android_intents', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(
      manifest,
      contains('<action android:name="${AppAction.intentAction}"'),
    );
  });

  test('should_keep_full_campus_names_when_registering_short_titles', () {
    const names = {
      '本科生教务系统': '本教务',
      '研究生教务系统': '研教务',
      '图书馆座位预约': '预座',
      '图书馆书籍查阅': '查书',
      '实验室开放平台': '实验室',
    };
    final text = AppLocalizationsZh();
    final tools = schoolActions('XAUAT', [
      CategoryModel(
        key: 'links',
        name: '校园',
        icon: '',
        index: 0,
        links: [
          for (final name in names.keys)
            LinkModel(
              key: name,
              name: name,
              url: name == '图书馆座位预约'
                  ? 'https://libspace.xauat.edu.cn/h5/'
                  : 'https://xauat.edu.cn/',
              index: 0,
            ),
        ],
      ),
    ]);
    expect({
      for (final tool in tools) tool.title(text): tool.shortTitle?.call(text),
    }, names);
    expect(settings.size(payment), ActionSize.square);
    expect(settings.size(actions['bus']!), ActionSize.row);
    expect(settings.size(actions['electricity']!), ActionSize.row);
  });

  test('should_enable_reservation_zoom_only_for_the_campus_https_origin', () {
    expect(
      isSeatReservation(Uri.parse('https://libspace.xauat.edu.cn/h5/')),
      isTrue,
    );
    for (final url in [
      'http://libspace.xauat.edu.cn/',
      'https://libspace.xauat.edu.cn.example.org/',
      'https://libspace.xauat.edu.cn:8888/',
      'https://user@libspace.xauat.edu.cn/',
      'https://swjw.xauat.edu.cn/',
      'about:blank',
    ]) {
      expect(isSeatReservation(Uri.parse(url)), isFalse, reason: url);
    }
  });

  test(
    'should_rank_campus_actions_before_settings_and_keep_ties_stable',
    () async {
      SharedPreferences.setMockInitialValues({});
      await PrefsService.init();
      final container = ProviderContainer(
        overrides: [
          schoolLinksProvider.overrideWith(
            (ref) async => const [
              CategoryModel(
                key: 'school',
                name: 'school',
                icon: '',
                index: 0,
                links: [
                  LinkModel(
                    key: 'seat',
                    name: '预约',
                    url: 'https://libspace.xauat.edu.cn/h5/',
                    index: 0,
                  ),
                  LinkModel(
                    key: 'edu',
                    name: '教务',
                    url: 'https://swjw.xauat.edu.cn/student/login',
                    index: 1,
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(schoolLinksProvider.future);
      final registry = container.read(actionsProvider);
      final ids = registry.keys.toList();
      expect(ids.take(2), ['payment.qrcode', schoolActionId('XAUAT', 'seat')]);
      expect(ids.reversed.take(3), ['license', 'agreement', 'privacy']);
      final library = registry[schoolActionId('XAUAT', 'seat')]!;
      final academic = registry[schoolActionId('XAUAT', 'edu')]!;
      expect(library.icon, isNot(academic.icon));
      expect(library.recommended, ActionSize.row);
      expect(academic.recommended, ActionSize.small);
    },
  );

  test('should_default_to_browser_only_for_xauat_campus_destinations', () {
    AppAction tool(String url, {String school = 'XAUAT'}) =>
        schoolActions(school, [
          CategoryModel(
            key: 'campus',
            name: '校内',
            icon: '',
            index: 0,
            links: [LinkModel(key: 'tool', name: '入口', url: url, index: 0)],
          ),
        ]).single;
    for (final url in [
      'https://swjw.xauat.edu.cn/student/login',
      'https://gmis.xauat.edu.cn/pyxx/',
      'http://catalog.lib.xauat.edu.cn/reader/login.php',
      'https://libspace.xauat.edu.cn/h5/',
      'https://xauat.edu.cn/',
      'http://10.99.144.34/',
    ]) {
      final action = tool(url);
      expect(settings.inBrowser(action), isTrue, reason: url);
      expect(settings.browser(action, false).inBrowser(action), isFalse);
      expect(settings.allows(action), isFalse);
      expect(settings.inBrowser(tool(url, school: 'OTHER')), isFalse);
    }
    for (final url in [
      'https://campus.example/?next=xauat.edu.cn',
      'https://notxauat.edu.cn',
      'https://xauat.edu.cn.example.org',
      'http://10.99.144.35',
    ]) {
      expect(settings.inBrowser(tool(url)), isFalse, reason: url);
    }
  });

  test('should_offer_only_campus_seat_booking_in_app_when_on_ios', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    AppAction tool(String school, String url) => schoolActions(school, [
      CategoryModel(
        key: 'library',
        name: '图书馆',
        icon: '',
        index: 0,
        links: [LinkModel(key: 'tool', name: '入口', url: url, index: 0)],
      ),
    ]).single;
    const url = 'https://libspace.xauat.edu.cn/h5/';
    final seat = tool('XAUAT', url);
    final edu = tool('XAUAT', 'https://swjw.xauat.edu.cn/');
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(supportsEmbeddedBrowser(seat), isTrue);
    expect(settings.browser(seat, false).inBrowser(seat), isFalse);
    expect(supportsEmbeddedBrowser(tool('OTHER', url)), isFalse);
    expect(supportsEmbeddedBrowser(edu), isFalse);
    expect(supportsEmbeddedBrowser(payment), isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(supportsEmbeddedBrowser(edu), isTrue);
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(supportsEmbeddedBrowser(seat), isFalse);
  });

  test('should_isolate_browser_preferences_when_tool_targets_change', () {
    AppAction seat(String school, String url) => schoolActions(school, [
      CategoryModel(
        key: 'library',
        name: '图书馆',
        icon: '',
        index: 0,
        links: [
          LinkModel(
            key: 'seats',
            name: '图书馆座位预约',
            icon: '📚',
            url: url,
            index: 0,
          ),
        ],
      ),
    ]).single;
    final library = seat('XAUAT', 'https://library.xauat.edu.cn/seats');
    final other = seat(
      'XAUAT',
      'https://library.xauat.edu.cn.example.org/seats',
    );
    expect(settings.inBrowser(library), isTrue);
    expect(settings.browser(library, false).inBrowser(library), isFalse);
    expect(settings.browser(library, true).inBrowser(other), isFalse);
    expect(
      settings.inBrowser(seat('OTHER', library.target.toString())),
      isFalse,
    );
    expect(settings.glyph(library), '📚');
    expect(
      settings.changed('icon:${library.id}', '👩‍🎓').glyph(library),
      '👩‍🎓',
    );
    expect(
      settings.changed('icon:${library.id}', qr.id).glyph(library),
      settings.glyph(qr),
    );
    expect(settings.glyph(payment), isNot(settings.glyph(qr)));
  });

  test('should_snap_to_supported_spans_when_dragging_resize_handle', () {
    expect(
      nearestActionSize(payment.sizes, ActionSize.small, const Offset(1, 1), 4),
      ActionSize.square,
    );
    expect(
      nearestActionSize(
        payment.sizes,
        ActionSize.square,
        const Offset(2, 0),
        4,
      ),
      ActionSize.wide,
    );
    expect(
      nearestActionSize(qr.sizes, ActionSize.row, const Offset(3, 1), 4),
      ActionSize.square,
    );
    expect(
      nearestActionSize(
        payment.sizes,
        ActionSize.square,
        const Offset(-1, -1),
        4,
      ),
      ActionSize.small,
    );
  });

  test('should_preserve_order_without_overlap_when_sizes_and_widths_vary', () {
    for (final width in [220.0, 320.0, 568.0, 800.0]) {
      final rects = packActions([
        ...ActionSize.values,
        ...ActionSize.values.reversed,
      ], width);
      for (final (index, rect) in rects.indexed) {
        expect(rect.right, lessThanOrEqualTo(width + 0.001));
        expect(rects.take(index).any(rect.overlaps), isFalse);
      }
    }
  });

  test('should_isolate_tools_when_school_or_destination_changes', () {
    List<AppAction> tools(String school, String url) => schoolActions(school, [
      CategoryModel(
        key: '1',
        name: 'test',
        icon: '',
        index: 0,
        links: [LinkModel(key: 'key', name: 'link', url: url, index: 0)],
      ),
    ]);
    final tool = tools('A', 'https://example.edu').single;
    final updated = tools('A', 'https://other.edu').single;
    expect(updated.id, tool.id);
    expect(tools('B', 'https://example.edu').single.id, isNot(tool.id));
    expect(settings.authorize(tool, true).allows(updated), isFalse);
    expect(tools('A', 'javascript:alert(1)'), isEmpty);
  });

  test(
    'should_expose_only_unique_explicit_routes_when_registering_actions',
    () {
      expect(actions.length, builtInActions.length);
      expect(
        actions.values.any((action) => action.route!.contains('Developer')),
        isFalse,
      );
      expect(
        actions.values.every(
          (action) => action.sizes.contains(action.recommended),
        ),
        isTrue,
      );
      expect(payment.tileId, '饭卡');
      expect(payment.route, isNot(qr.route));
    },
  );

  test('should_enforce_both_gates_when_payment_is_requested', () {
    expect(settings.allows(payment), isTrue);
    expect(settings.allows(qr), isFalse);
    final allowed = settings.authorize(qr, true);
    expect(allowed.allows(qr), isTrue);
    expect(allowed.changed('external', false).allows(qr), isFalse);
    expect(allowed.authorize(qr, false).allows(qr), isFalse);
    expect(
      settings.authorize(actions['mcp']!, true).allows(actions['mcp']!),
      isFalse,
    );
  });

  test('should_recover_defaults_when_saved_sizes_or_slots_are_invalid', () {
    expect(settings.changed('slots', ['oops']).slots, [
      'payment.qrcode',
      '',
      '',
      '',
    ]);
    expect(
      settings.changed('size:payment', 'bad').size(payment),
      ActionSize.square,
    );
    expect(
      settings.changed('size:payment', 'small').size(payment),
      ActionSize.small,
    );
  });
}
