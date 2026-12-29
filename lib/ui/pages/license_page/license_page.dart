import 'dart:async' show Future;

import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';

import '../../../core/extensions/localization_extensions.dart';

class LicensePage extends StatefulWidget {
  const LicensePage({super.key});

  @override
  State<LicensePage> createState() => _LicensePageState();
}

class _LicensePageState extends State<LicensePage> {
  String _licenseText = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadLicense();
  }

  Future<void> _loadLicense() async {
    try {
      final licenseContent = await rootBundle.loadString('LICENSE');
      setState(() {
        _licenseText = licenseContent;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _licenseText = context.l10n.licenseLoadFailed;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return McPageScaffold.builder(
      title: context.l10n.openSourceLicense,
      bodyBuilder: (context, safePadding) => _loading
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(McSpacing.xl),
                child: McLoading(
                  title: context.l10n.licenseLoading,
                  message: context.l10n.licenseLoadingSubtitle,
                ),
              ),
            )
          : SingleChildScrollView(
              padding: safePadding + const EdgeInsets.all(McSpacing.md),
              child: SelectableText(_licenseText),
            ),
    );
  }
}
