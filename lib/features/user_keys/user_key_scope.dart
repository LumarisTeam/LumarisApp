import '../../l10n/app_localizations.dart';

/// 服务端允许授予的一项只读权限。
class UserKeyScope {
  const UserKeyScope({
    required this.scope,
    required this.name,
    this.sensitive = false,
    this.exclusive = false,
    this.requires,
  });

  factory UserKeyScope.fromJson(Map<String, dynamic> json) => UserKeyScope(
    scope: json['scope'] as String,
    name: json['name'] as String,
    sensitive: json['sensitive'] as bool? ?? false,
    exclusive: json['exclusive'] as bool? ?? false,
    requires: json['requires'] as String?,
  );

  static const String courses = 'courses:read';
  static const String exams = 'exams:read';
  static const String scores = 'scores:read';
  static const String progress = 'progress:read';
  static const String program = 'program:read';

  /// 日历密钥写在订阅链接里，只能单独使用。
  static const String calendar = 'calendar:read';

  final String scope;

  /// 服务端给出的名称，App 还不认识这项权限时使用。
  final String name;
  final bool sensitive;
  final bool exclusive;

  /// 必须同时授予的权限。
  final String? requires;

  String label(AppLocalizations l10n) =>
      _knownLabel(l10n, scope) ?? (name.isEmpty ? scope : name);

  static String labelOf(AppLocalizations l10n, String scope) =>
      _knownLabel(l10n, scope) ?? scope;

  static String? _knownLabel(AppLocalizations l10n, String scope) =>
      switch (scope) {
        courses => l10n.accessKeysCourses,
        exams => l10n.accessKeysExams,
        'exams.seat:read' => l10n.accessKeysExamSeats,
        scores => l10n.accessKeysScores,
        progress => l10n.accessKeysProgress,
        program => l10n.accessKeysProgram,
        calendar => l10n.accessKeysCalendar,
        _ => null,
      };

  /// 勾选或取消一项后的结果，同时处理权限之间的依赖。
  static Set<String> toggle(
    List<UserKeyScope> available,
    Set<String> selected,
    UserKeyScope changed,
    bool value,
  ) {
    final result = {...selected};
    if (value) {
      result.add(changed.scope);
      if (changed.requires case final required?) result.add(required);
    } else {
      result.remove(changed.scope);
      for (final scope in available) {
        if (scope.requires == changed.scope) result.remove(scope.scope);
      }
    }
    return result;
  }
}

/// 密钥记录中的权限。
List<String> userKeyScopes(Map<String, dynamic> key) => [
  for (final scope in key['scopes'] as List<dynamic>? ?? const [])
    scope as String,
];

bool isCalendarKey(Map<String, dynamic> key) =>
    userKeyScopes(key).contains(UserKeyScope.calendar);
