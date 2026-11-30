import 'package:ios_club_app/core/services/prefs_service.dart';
import 'package:ios_club_app/features/education/models/login_method.dart';
import 'package:ios_club_app/state/prefs_keys.dart';

/// 记录当前登录态是通过「账号密码」还是「WebView 统一身份认证」获得的。
///
/// 该值决定 401 时是否还能尝试密码静默重登，以及 `getUserData()` 是否
/// 允许使用超过 20 分钟的会话。
class LoginMethodService {
  const LoginMethodService._();

  static LoginMethod get current {
    if (!PrefsService.isInitialized) {
      return LoginMethod.password;
    }
    return LoginMethod.fromValue(
      PrefsService.instance.getInt(PrefsKeys.LOGIN_METHOD),
    );
  }

  static Future<void> save(LoginMethod method) async {
    if (!PrefsService.isInitialized) {
      return;
    }
    await PrefsService.instance.setInt(PrefsKeys.LOGIN_METHOD, method.value);
  }
}
