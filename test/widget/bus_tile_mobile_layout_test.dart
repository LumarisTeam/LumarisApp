import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:ios_club_app/l10n/app_localizations.dart';
import 'package:ios_club_app/state/app_states.dart';
import 'package:ios_club_app/state/bus_tile_store.dart';
import 'package:ios_club_app/ui/components/tiles/bus_tile.dart';

class _LoadedBusStore extends BusTileStore {
  @override
  BusTileState build() => const BusTileState(isLoading: false);
}

void main() {
  testWidgets('should_show_complete_no_bus_status_when_tile_is_phone_width', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [busTileStoreProvider.overrideWith(_LoadedBusStore.new)],
        child: MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: Center(
              // A two-column grid on a 320-wide phone, with 16px gaps/margins.
              child: SizedBox(width: 136, height: 136, child: BusTile()),
            ),
          ),
        ),
      ),
    );
    final BuildContext context = tester.element(find.byType(BusTile));
    final String status = AppLocalizations.of(context).noBusToday;
    final Finder paragraph = find.descendant(
      of: find.text(status),
      matching: find.byType(RichText),
    );
    final RenderParagraph rendered = tester.renderObject(paragraph);
    expect(rendered.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
  });
}
