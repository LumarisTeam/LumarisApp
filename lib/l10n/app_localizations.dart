import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_ko.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
    Locale('fr'),
    Locale('ja'),
    Locale('ko'),
    Locale('ru'),
    Locale('zh'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  ];

  /// 课表适配仓库导入简称
  ///
  /// In zh, this message translates to:
  /// **'仓库导入'**
  String get warehouseShortTitle;

  /// 课表个性化配置简称
  ///
  /// In zh, this message translates to:
  /// **'个性化'**
  String get styleShortTitle;

  /// 开源许可证简称
  ///
  /// In zh, this message translates to:
  /// **'许可证'**
  String get licenseShortTitle;

  /// 首页紧凑卡片上的图书馆座位预约简称
  ///
  /// In zh, this message translates to:
  /// **'预座'**
  String get seatShortTitle;

  /// 首页紧凑卡片上的校园工具箱简称
  ///
  /// In zh, this message translates to:
  /// **'工具箱'**
  String get toolboxShortTitle;

  /// 图书馆预约页缩放与浏览器登录说明
  ///
  /// In zh, this message translates to:
  /// **'预约页支持双指缩放，可能需要重新登录。点右上角指南针可切换到浏览器。'**
  String get reservationBrowserHint;

  /// 首页快捷功能使用说明
  ///
  /// In zh, this message translates to:
  /// **'在「设置与关于 → 快捷功能」选择首页卡片。点首页的「编辑」，长按卡片排序，拖动右下角调整大小。'**
  String get helpShortcuts;

  /// Android 快捷入口说明
  ///
  /// In zh, this message translates to:
  /// **'长按首页卡片可添加到桌面。应用长按菜单、控制中心磁贴和外部调用权限可在快捷功能中分别设置。'**
  String get helpAndroidShortcuts;

  /// 快捷图标
  ///
  /// In zh, this message translates to:
  /// **'快捷图标'**
  String get actionIcon;

  /// 请输入一个 Emoji
  ///
  /// In zh, this message translates to:
  /// **'请输入一个 Emoji'**
  String get actionEmojiHint;

  /// 使用应用内浏览器打开
  ///
  /// In zh, this message translates to:
  /// **'使用应用内浏览器打开'**
  String get actionBrowser;

  /// 复用浏览器中该网站的登录状态。首次使用可能需要登录。
  ///
  /// In zh, this message translates to:
  /// **'复用浏览器中该网站的登录状态。首次使用可能需要登录。'**
  String get actionBrowserHint;

  /// 复制 Android Intent 动作
  ///
  /// In zh, this message translates to:
  /// **'复制 Android Intent 动作'**
  String get actionIntentCopy;

  /// 复制 Android Intent 的字符串 Extra id 的值
  ///
  /// In zh, this message translates to:
  /// **'复制字符串 Extra（id）'**
  String get actionIntentIdCopy;

  /// 桌面快捷方式未收到系统确认时的权限指引
  ///
  /// In zh, this message translates to:
  /// **'未收到桌面添加确认。若没有出现系统弹窗，请在应用权限中允许「创建桌面快捷方式」，并确认当前桌面支持此功能。'**
  String get actionPinUnconfirmed;

  /// 应用长按菜单
  ///
  /// In zh, this message translates to:
  /// **'应用长按菜单'**
  String get actionMenu;

  /// 控制中心磁贴
  ///
  /// In zh, this message translates to:
  /// **'控制中心磁贴'**
  String get actionSlots;

  /// 允许外部应用调用
  ///
  /// In zh, this message translates to:
  /// **'允许外部应用调用'**
  String get actionAllow;

  /// iOS 系统快捷入口添加说明
  ///
  /// In zh, this message translates to:
  /// **'开启外部调用并授权所需功能后，在快捷指令、控制中心或锁定屏幕中搜索“光序”。添加桌面小组件后，长按编辑可选择功能。'**
  String get iosShortcutGuide;

  /// 全部功能
  ///
  /// In zh, this message translates to:
  /// **'全部功能'**
  String get actionAll;

  /// 该功能不可用或未授权
  ///
  /// In zh, this message translates to:
  /// **'该功能不可用或未授权'**
  String get actionUnavailable;

  /// 未配置
  ///
  /// In zh, this message translates to:
  /// **'未配置'**
  String get actionEmpty;

  /// 长按菜单最多可选 4 项
  ///
  /// In zh, this message translates to:
  /// **'长按菜单最多可选 4 项'**
  String get actionLimit;

  ///
  ///
  /// In zh, this message translates to:
  /// **'光序'**
  String get appName;

  ///
  ///
  /// In zh, this message translates to:
  /// **'试着把大学囊括其中'**
  String get appSlogan;

  ///
  ///
  /// In zh, this message translates to:
  /// **'致力于为大学生提供更好的服务'**
  String get tagline;

  ///
  ///
  /// In zh, this message translates to:
  /// **'首页'**
  String get home;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课表'**
  String get schedule;

  ///
  ///
  /// In zh, this message translates to:
  /// **'成绩'**
  String get score;

  ///
  ///
  /// In zh, this message translates to:
  /// **'我的'**
  String get profile;

  ///
  ///
  /// In zh, this message translates to:
  /// **'电费'**
  String get electricity;

  ///
  ///
  /// In zh, this message translates to:
  /// **'校车'**
  String get schoolBus;

  ///
  ///
  /// In zh, this message translates to:
  /// **'饭卡'**
  String get payment;

  ///
  ///
  /// In zh, this message translates to:
  /// **'地图'**
  String get map;

  ///
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get settings;

  ///
  ///
  /// In zh, this message translates to:
  /// **'基本设置'**
  String get basicSettings;

  ///
  ///
  /// In zh, this message translates to:
  /// **'版本'**
  String get version;

  ///
  ///
  /// In zh, this message translates to:
  /// **'小组件'**
  String get widgets;

  ///
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get about;

  ///
  ///
  /// In zh, this message translates to:
  /// **'其他'**
  String get other;

  ///
  ///
  /// In zh, this message translates to:
  /// **'意见反馈'**
  String get feedback;

  ///
  ///
  /// In zh, this message translates to:
  /// **'提交问题或建议，帮助我们改进'**
  String get feedbackSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'问题描述'**
  String get feedbackContentLabel;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请描述你遇到的问题'**
  String get feedbackContentHint;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请填写问题描述'**
  String get feedbackContentRequired;

  ///
  ///
  /// In zh, this message translates to:
  /// **'联系方式'**
  String get feedbackContactLabel;

  ///
  ///
  /// In zh, this message translates to:
  /// **'手机号 / 邮箱 / QQ 等'**
  String get feedbackContactHint;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请填写联系方式'**
  String get feedbackContactRequired;

  ///
  ///
  /// In zh, this message translates to:
  /// **'图片（选填，最多 6 张）'**
  String get feedbackImagesLabel;

  ///
  ///
  /// In zh, this message translates to:
  /// **'添加图片'**
  String get feedbackAddImage;

  ///
  ///
  /// In zh, this message translates to:
  /// **'提交'**
  String get feedbackSubmit;

  ///
  ///
  /// In zh, this message translates to:
  /// **'提交中…'**
  String get feedbackSubmitting;

  ///
  ///
  /// In zh, this message translates to:
  /// **'反馈已提交，感谢你的支持！'**
  String get feedbackSubmitSuccess;

  ///
  ///
  /// In zh, this message translates to:
  /// **'选择图片失败，请重试'**
  String get feedbackPickImageFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'图片上传失败，请重试'**
  String get feedbackImageUploadFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'最多上传 6 张图片'**
  String get feedbackImageTooMany;

  ///
  ///
  /// In zh, this message translates to:
  /// **'刷新数据'**
  String get refreshData;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在刷新数据...'**
  String get refreshingData;

  ///
  ///
  /// In zh, this message translates to:
  /// **'刷新数据成功'**
  String get refreshDataSuccess;

  ///
  ///
  /// In zh, this message translates to:
  /// **'刷新数据失败'**
  String get refreshDataFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'外观'**
  String get appearance;

  ///
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get followSystem;

  ///
  ///
  /// In zh, this message translates to:
  /// **'浅色'**
  String get light;

  ///
  ///
  /// In zh, this message translates to:
  /// **'深色'**
  String get dark;

  ///
  ///
  /// In zh, this message translates to:
  /// **'语言'**
  String get language;

  ///
  ///
  /// In zh, this message translates to:
  /// **'跟随系统'**
  String get systemLanguage;

  ///
  ///
  /// In zh, this message translates to:
  /// **'简体中文'**
  String get simplifiedChinese;

  ///
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get english;

  ///
  ///
  /// In zh, this message translates to:
  /// **'日本語'**
  String get japanese;

  ///
  ///
  /// In zh, this message translates to:
  /// **'Русский'**
  String get russian;

  ///
  ///
  /// In zh, this message translates to:
  /// **'Français'**
  String get french;

  ///
  ///
  /// In zh, this message translates to:
  /// **'Deutsch'**
  String get german;

  ///
  ///
  /// In zh, this message translates to:
  /// **'한국어'**
  String get korean;

  ///
  ///
  /// In zh, this message translates to:
  /// **'繁體中文'**
  String get traditionalChinese;

  ///
  ///
  /// In zh, this message translates to:
  /// **'制作团队'**
  String get team;

  ///
  ///
  /// In zh, this message translates to:
  /// **'Lumaris Team'**
  String get teamName;

  ///
  ///
  /// In zh, this message translates to:
  /// **'开源协议'**
  String get openSourceLicense;

  ///
  ///
  /// In zh, this message translates to:
  /// **'MIT License'**
  String get mitLicense;

  ///
  ///
  /// In zh, this message translates to:
  /// **'隐私协议'**
  String get privacyPolicy;

  ///
  ///
  /// In zh, this message translates to:
  /// **'了解我们如何保护你的隐私'**
  String get privacyPolicySubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'用户协议'**
  String get userAgreement;

  ///
  ///
  /// In zh, this message translates to:
  /// **'使用本应用即表示你同意本协议'**
  String get userAgreementSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'在浏览器中打开'**
  String get protocolOpenInBrowser;

  ///
  ///
  /// In zh, this message translates to:
  /// **'当前平台无法在应用内显示协议内容，请前往浏览器查看。'**
  String get protocolInlineUnsupported;

  ///
  ///
  /// In zh, this message translates to:
  /// **'无法打开协议页面'**
  String get protocolOpenFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'清除缓存'**
  String get clearCache;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在清除缓存...'**
  String get clearingCache;

  ///
  ///
  /// In zh, this message translates to:
  /// **'缓存清除成功'**
  String get cacheCleared;

  ///
  ///
  /// In zh, this message translates to:
  /// **'确定清除缓存吗？'**
  String get confirmClearCacheTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'这将删除所有缓存的数据，下次打开应用需要重新加载数据'**
  String get confirmClearCacheContent;

  ///
  ///
  /// In zh, this message translates to:
  /// **'退出教务系统'**
  String get logoutEduSystem;

  ///
  ///
  /// In zh, this message translates to:
  /// **'确定退出登录吗？'**
  String get confirmLogoutTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'退出后需要重新登录才能访问教务系统数据'**
  String get confirmLogoutContent;

  ///
  ///
  /// In zh, this message translates to:
  /// **'退出登录'**
  String get logout;

  ///
  ///
  /// In zh, this message translates to:
  /// **'协议授权状态 [Debug]'**
  String get agreementAuthDebug;

  ///
  ///
  /// In zh, this message translates to:
  /// **'关闭后下次启动将重新显示授权页'**
  String get agreementAuthDebugSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'添加到桌面'**
  String get addToDesktop;

  ///
  ///
  /// In zh, this message translates to:
  /// **'添加小组件到桌面'**
  String get widgetSetupTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请按照以下步骤操作：'**
  String get widgetSetupIntro;

  ///
  ///
  /// In zh, this message translates to:
  /// **'长按手机桌面空白处'**
  String get widgetSetupStep1;

  ///
  ///
  /// In zh, this message translates to:
  /// **'点击“小组件”或“Widgets”选项'**
  String get widgetSetupStep2;

  ///
  ///
  /// In zh, this message translates to:
  /// **'找到“光序”并选择合适的小组件'**
  String get widgetSetupStep3;

  ///
  ///
  /// In zh, this message translates to:
  /// **'将小组件拖拽到桌面合适位置'**
  String get widgetSetupStep4;

  ///
  ///
  /// In zh, this message translates to:
  /// **'提示：小组件可以显示今日课程等信息，方便快速查看'**
  String get widgetSetupTip;

  ///
  ///
  /// In zh, this message translates to:
  /// **'已添加到桌面'**
  String get widgetAddSuccess;

  ///
  ///
  /// In zh, this message translates to:
  /// **'当前桌面不支持一键添加，请按以下步骤手动添加：'**
  String get widgetSetupAndroidUnsupported;

  ///
  ///
  /// In zh, this message translates to:
  /// **'iOS 不允许 App 直接添加小组件，请按以下步骤手动添加：'**
  String get widgetSetupIosUnsupported;

  ///
  ///
  /// In zh, this message translates to:
  /// **'点击屏幕左上角的「+」按钮'**
  String get widgetSetupIosStep2;

  ///
  ///
  /// In zh, this message translates to:
  /// **'搜索「光序」，选择「课表」小组件'**
  String get widgetSetupIosStep3;

  ///
  ///
  /// In zh, this message translates to:
  /// **'选择尺寸后点击「添加小组件」'**
  String get widgetSetupIosStep4;

  ///
  ///
  /// In zh, this message translates to:
  /// **'没有检测到小组件被添加到桌面，请按以下步骤手动添加：'**
  String get widgetSetupNotAdded;

  ///
  ///
  /// In zh, this message translates to:
  /// **'小米 / 红米机型需要先允许光序「创建桌面快捷方式」：设置 → 应用管理 → 光序 → 权限 → 桌面快捷方式。'**
  String get widgetSetupShortcutPermissionHint;

  ///
  ///
  /// In zh, this message translates to:
  /// **'去桌面手动添加'**
  String get widgetSetupOpenHomeScreen;

  ///
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get cancel;

  /// 更新下载弹窗标题
  ///
  /// In zh, this message translates to:
  /// **'正在下载更新 {version}'**
  String downloadingUpdateTitle(Object version);

  /// 更新下载成功提示
  ///
  /// In zh, this message translates to:
  /// **'下载完成，正在安装...'**
  String get downloadCompletedInstalling;

  /// 更新下载失败提示
  ///
  /// In zh, this message translates to:
  /// **'下载失败'**
  String get downloadFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'确认'**
  String get confirm;

  ///
  ///
  /// In zh, this message translates to:
  /// **'返回'**
  String get back;

  ///
  ///
  /// In zh, this message translates to:
  /// **'收起侧边栏'**
  String get collapseSidebar;

  ///
  ///
  /// In zh, this message translates to:
  /// **'展开侧边栏'**
  String get expandSidebar;

  ///
  ///
  /// In zh, this message translates to:
  /// **'未登录'**
  String get notLoggedIn;

  ///
  ///
  /// In zh, this message translates to:
  /// **'教务系统'**
  String get academicSystem;

  ///
  ///
  /// In zh, this message translates to:
  /// **'点击登录'**
  String get clickToLogin;

  ///
  ///
  /// In zh, this message translates to:
  /// **'关闭窗口'**
  String get closeWindow;

  ///
  ///
  /// In zh, this message translates to:
  /// **'选择您要执行的操作'**
  String get closeWindowChoice;

  ///
  ///
  /// In zh, this message translates to:
  /// **'显示窗口'**
  String get showWindow;

  ///
  ///
  /// In zh, this message translates to:
  /// **'最小化到任务栏'**
  String get minimizeToTray;

  ///
  ///
  /// In zh, this message translates to:
  /// **'退出程序'**
  String get quitApp;

  ///
  ///
  /// In zh, this message translates to:
  /// **'去设置'**
  String get goToSettings;

  ///
  ///
  /// In zh, this message translates to:
  /// **'去授权'**
  String get goAuthorize;

  ///
  ///
  /// In zh, this message translates to:
  /// **'需要权限'**
  String get permissionRequired;

  ///
  ///
  /// In zh, this message translates to:
  /// **'该功能需要您授予相应权限才能正常使用'**
  String get permissionRequiredContent;

  ///
  ///
  /// In zh, this message translates to:
  /// **'权限已拒绝'**
  String get permissionDenied;

  ///
  ///
  /// In zh, this message translates to:
  /// **'该权限已被拒绝。请前往系统设置手动开启。'**
  String get permissionDeniedContent;

  ///
  ///
  /// In zh, this message translates to:
  /// **'有新版本了！'**
  String get updateAvailable;

  ///
  ///
  /// In zh, this message translates to:
  /// **'忽略本次更新'**
  String get ignoreThisUpdate;

  ///
  ///
  /// In zh, this message translates to:
  /// **'忽略所有更新'**
  String get ignoreAllUpdates;

  ///
  ///
  /// In zh, this message translates to:
  /// **'前往浏览器更新'**
  String get goToBrowserUpdate;

  ///
  ///
  /// In zh, this message translates to:
  /// **'前往浏览器'**
  String get goToBrowser;

  ///
  ///
  /// In zh, this message translates to:
  /// **'暂不更新'**
  String get dontUpdate;

  ///
  ///
  /// In zh, this message translates to:
  /// **'是否更新最新版本: {version}'**
  String confirmUpdateTitle(String version);

  ///
  ///
  /// In zh, this message translates to:
  /// **'发现新版本可用，将在浏览器中打开下载链接，是否继续？'**
  String get confirmUpdateContent;

  ///
  ///
  /// In zh, this message translates to:
  /// **'更新日志'**
  String get updateLog;

  ///
  ///
  /// In zh, this message translates to:
  /// **'忽略版本更新'**
  String get ignoreVersionUpdate;

  ///
  ///
  /// In zh, this message translates to:
  /// **'已打开浏览器，请在浏览器中下载安装更新'**
  String get updateOpened;

  ///
  ///
  /// In zh, this message translates to:
  /// **'打开更新链接失败'**
  String get openUpdateFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请先登录'**
  String get loginRequired;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请先登录教务处账号'**
  String get pleaseLoginEduAccount;

  ///
  ///
  /// In zh, this message translates to:
  /// **'加载失败，点击重试'**
  String get loadFailedTapRetry;

  ///
  ///
  /// In zh, this message translates to:
  /// **'暂无数据'**
  String get empty;

  ///
  ///
  /// In zh, this message translates to:
  /// **'加载中'**
  String get loading;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在同步数据'**
  String get syncingData;

  ///
  ///
  /// In zh, this message translates to:
  /// **'网络较慢时可能需要几秒，请稍等一下'**
  String get syncingDataSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'学分概览'**
  String get creditOverview;

  /// Title above the total credits for a study module
  ///
  /// In zh, this message translates to:
  /// **'{module}学分'**
  String studyCreditTitle(String module);

  ///
  ///
  /// In zh, this message translates to:
  /// **'完成度'**
  String get completionRate;

  /// 培养方案完成情况页面
  ///
  /// In zh, this message translates to:
  /// **'培养方案完成情况'**
  String get programCompletion;

  /// 剩余学分
  ///
  /// In zh, this message translates to:
  /// **'还需 {value} 学分'**
  String creditsRemaining(String value);

  /// 培养方案完成情况页面
  ///
  /// In zh, this message translates to:
  /// **'学分已达标'**
  String get creditTargetMet;

  /// 培养方案完成情况页面
  ///
  /// In zh, this message translates to:
  /// **'未设置学分要求'**
  String get creditTargetUnset;

  /// 密码框显示按钮的朗读文字
  ///
  /// In zh, this message translates to:
  /// **'显示密码'**
  String get showPasswordLabel;

  /// 密码框隐藏按钮的朗读文字
  ///
  /// In zh, this message translates to:
  /// **'隐藏密码'**
  String get hidePasswordLabel;

  /// 总览图例：已修学分
  ///
  /// In zh, this message translates to:
  /// **'已修'**
  String get creditsEarned;

  /// 总览图例：还差的学分
  ///
  /// In zh, this message translates to:
  /// **'还需'**
  String get creditsNeeded;

  /// 模块筛选：全部
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get programFilterAll;

  /// 模块筛选：只看未完成
  ///
  /// In zh, this message translates to:
  /// **'未完成'**
  String get programFilterIncomplete;

  /// 教务培养方案审核结果
  ///
  /// In zh, this message translates to:
  /// **'通过'**
  String get auditPassed;

  /// 教务培养方案审核结果
  ///
  /// In zh, this message translates to:
  /// **'未通过'**
  String get auditFailed;

  /// 教务培养方案审核结果
  ///
  /// In zh, this message translates to:
  /// **'在读'**
  String get auditTaking;

  /// 教务培养方案审核结果
  ///
  /// In zh, this message translates to:
  /// **'未修'**
  String get auditUnstudied;

  /// 教务培养方案审核结果
  ///
  /// In zh, this message translates to:
  /// **'计划外完成情况'**
  String get auditOuter;

  /// 教务培养方案审核结果
  ///
  /// In zh, this message translates to:
  /// **'必修'**
  String get auditRequired;

  /// 教务培养方案审核结果
  ///
  /// In zh, this message translates to:
  /// **'选修'**
  String get auditElective;

  /// 教务培养方案审核结果
  ///
  /// In zh, this message translates to:
  /// **'开课学期'**
  String get auditTerm;

  /// 教务培养方案审核结果
  ///
  /// In zh, this message translates to:
  /// **'实际完成'**
  String get auditActual;

  /// 教务培养方案审核结果
  ///
  /// In zh, this message translates to:
  /// **'子模块'**
  String get auditChildren;

  /// 教务培养方案审核结果
  ///
  /// In zh, this message translates to:
  /// **'系统检查'**
  String get auditSystem;

  /// 教务培养方案审核结果
  ///
  /// In zh, this message translates to:
  /// **'所有模块均已完成'**
  String get auditComplete;

  /// 教务培养方案审核结果
  ///
  /// In zh, this message translates to:
  /// **'待确认'**
  String get auditUnknown;

  ///
  ///
  /// In zh, this message translates to:
  /// **'分项学分'**
  String get itemizedCredits;

  ///
  ///
  /// In zh, this message translates to:
  /// **'当前时间存在多个冲突课程'**
  String get courseConflict;

  /// 课程提醒通知渠道名称
  ///
  /// In zh, this message translates to:
  /// **'课程通知'**
  String get notificationCourseChannelName;

  /// 课程提醒通知渠道描述
  ///
  /// In zh, this message translates to:
  /// **'进行每日课表的课程通知'**
  String get notificationCourseChannelDescription;

  /// 课程提醒通知渠道描述
  ///
  /// In zh, this message translates to:
  /// **'进行每日课表的课程通知，提前{minutes}分钟进行通知'**
  String notificationCourseAdvanceDescription(Object minutes);

  /// 待办提醒通知渠道名称
  ///
  /// In zh, this message translates to:
  /// **'待办事务提醒'**
  String get notificationTodoChannelName;

  /// 待办提醒通知渠道描述
  ///
  /// In zh, this message translates to:
  /// **'待办事务截止提醒'**
  String get notificationTodoChannelDescription;

  /// 课程提醒标题
  ///
  /// In zh, this message translates to:
  /// **'课程提醒'**
  String get courseReminderTitle;

  /// 课程提醒正文后缀
  ///
  /// In zh, this message translates to:
  /// **'将在{minutes}分钟后开始'**
  String courseReminderStartsIn(Object minutes);

  /// 后台运行权限标题
  ///
  /// In zh, this message translates to:
  /// **'允许后台运行'**
  String get allowBackgroundRun;

  /// 后台运行权限说明
  ///
  /// In zh, this message translates to:
  /// **'为了确保课程提醒能准时响铃，请允许应用在后台运行（忽略电池优化）。'**
  String get allowBackgroundRunContent;

  /// 闹钟权限标题
  ///
  /// In zh, this message translates to:
  /// **'请允许使用闹钟'**
  String get allowScheduleAlarm;

  /// 闹钟权限说明
  ///
  /// In zh, this message translates to:
  /// **'您需要允许使用闹钟才能使用通知功能'**
  String get allowScheduleAlarmContent;

  /// 保存失败提示
  ///
  /// In zh, this message translates to:
  /// **'保存失败，请重试'**
  String get saveFailedRetry;

  /// 切换显示状态失败提示
  ///
  /// In zh, this message translates to:
  /// **'切换显示状态失败'**
  String get toggleTileVisibilityFailed;

  /// 重置失败提示
  ///
  /// In zh, this message translates to:
  /// **'重置失败'**
  String get resetFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'网络连接失败，请检查网络设置'**
  String get networkError;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请求超时，请检查网络连接'**
  String get requestTimeout;

  ///
  ///
  /// In zh, this message translates to:
  /// **'服务器错误，请稍后重试'**
  String get serverError;

  ///
  ///
  /// In zh, this message translates to:
  /// **'未知错误，请重试'**
  String get unknownError;

  ///
  ///
  /// In zh, this message translates to:
  /// **'欢迎使用 光序'**
  String get agreementWelcomeTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'在使用本应用前，请仔细阅读并同意以下协议。我们将严格遵守相关法律法规，保护您的个人信息安全。'**
  String get agreementDescription;

  ///
  ///
  /// In zh, this message translates to:
  /// **'了解我们如何收集、使用和保护你的个人信息'**
  String get agreementPrivacyDescription;

  ///
  ///
  /// In zh, this message translates to:
  /// **'了解使用本应用的权利、义务和免责条款'**
  String get agreementUserDescription;

  ///
  ///
  /// In zh, this message translates to:
  /// **'点击上方卡片可查看协议全文。继续使用即表示你已阅读并同意以上协议。'**
  String get agreementReadTip;

  ///
  ///
  /// In zh, this message translates to:
  /// **'同意并继续'**
  String get agreeAndContinue;

  ///
  ///
  /// In zh, this message translates to:
  /// **'不同意'**
  String get disagree;

  ///
  ///
  /// In zh, this message translates to:
  /// **'我已阅读并同意'**
  String get loginAgreementPrefix;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请先阅读并同意用户协议和隐私协议'**
  String get loginAgreementRequired;

  ///
  ///
  /// In zh, this message translates to:
  /// **'开发团队：Lumaris Team\n代码仓库：https://gitee.com/luckyfishisdashen/iOSClub.AppMobile'**
  String get privacyContact;

  ///
  ///
  /// In zh, this message translates to:
  /// **'开发团队：Lumaris Team\n代码仓库：https://gitee.com/luckyfishisdashen/iOSClub.AppMobile'**
  String get userAgreementContact;

  ///
  ///
  /// In zh, this message translates to:
  /// **'关于作者'**
  String get aboutAuthor;

  ///
  ///
  /// In zh, this message translates to:
  /// **'核心团队'**
  String get coreTeam;

  ///
  ///
  /// In zh, this message translates to:
  /// **'特别致谢'**
  String get specialThanks;

  ///
  ///
  /// In zh, this message translates to:
  /// **'联系我们'**
  String get contactUs;

  ///
  ///
  /// In zh, this message translates to:
  /// **'致谢'**
  String get thanksTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'感谢所有为本项目贡献代码、提出建议和报告问题的开发者和用户。你们的支持是我们前进的动力。特别感谢所有测试人员在开发阶段的辛勤付出。'**
  String get thanksContent;

  ///
  ///
  /// In zh, this message translates to:
  /// **'GitHub 仓库'**
  String get githubRepository;

  ///
  ///
  /// In zh, this message translates to:
  /// **'加入我们'**
  String get joinUs;

  ///
  ///
  /// In zh, this message translates to:
  /// **'Made with ❤️ in Xi\'an'**
  String get madeWithLove;

  ///
  ///
  /// In zh, this message translates to:
  /// **'🎉 彩蛋'**
  String get easterEggTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'恭喜你发现了隐藏彩蛋！'**
  String get easterEggFound;

  ///
  ///
  /// In zh, this message translates to:
  /// **'你是少数知道这个秘密的人之一！\n\n感谢你对光序的喜爱与支持。\n\n继续探索，也许还有更多惊喜等着你...'**
  String get easterEggContent;

  ///
  ///
  /// In zh, this message translates to:
  /// **'字体设置'**
  String get fontSetting;

  ///
  ///
  /// In zh, this message translates to:
  /// **'为桌面平台选择字体(下次打开时才会应用)'**
  String get fontSettingSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'系统默认'**
  String get systemDefault;

  ///
  ///
  /// In zh, this message translates to:
  /// **'自定义'**
  String get customFont;

  ///
  ///
  /// In zh, this message translates to:
  /// **'触觉反馈'**
  String get hapticFeedback;

  ///
  ///
  /// In zh, this message translates to:
  /// **'底部导航栏点击时震动'**
  String get hapticFeedbackSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'液态玻璃'**
  String get liquidGlass;

  ///
  ///
  /// In zh, this message translates to:
  /// **'关闭后恢复毛玻璃和贴底导航栏'**
  String get liquidGlassSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'显示明日课程'**
  String get showTomorrowCourses;

  ///
  ///
  /// In zh, this message translates to:
  /// **'当今日无课时显示明日课程'**
  String get showTomorrowCoursesSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程通知'**
  String get courseReminder;

  ///
  ///
  /// In zh, this message translates to:
  /// **'上课前进行提醒'**
  String get courseReminderSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'提前几分钟提醒'**
  String get remindMinutesBefore;

  ///
  ///
  /// In zh, this message translates to:
  /// **'{n}分钟'**
  String remindMinutes(int n);

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程页'**
  String get schedulePage;

  ///
  ///
  /// In zh, this message translates to:
  /// **'成绩页'**
  String get scorePage;

  ///
  ///
  /// In zh, this message translates to:
  /// **'个人页'**
  String get profilePage;

  ///
  ///
  /// In zh, this message translates to:
  /// **'打开应用的第一个页面'**
  String get firstPageOnLaunch;

  ///
  ///
  /// In zh, this message translates to:
  /// **'周日'**
  String get sunday;

  ///
  ///
  /// In zh, this message translates to:
  /// **'周一'**
  String get monday;

  ///
  ///
  /// In zh, this message translates to:
  /// **'周二'**
  String get tuesday;

  ///
  ///
  /// In zh, this message translates to:
  /// **'周三'**
  String get wednesday;

  ///
  ///
  /// In zh, this message translates to:
  /// **'周四'**
  String get thursday;

  ///
  ///
  /// In zh, this message translates to:
  /// **'周五'**
  String get friday;

  ///
  ///
  /// In zh, this message translates to:
  /// **'周六'**
  String get saturday;

  ///
  ///
  /// In zh, this message translates to:
  /// **'日'**
  String get sundayShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'一'**
  String get mondayShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'二'**
  String get tuesdayShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'三'**
  String get wednesdayShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'四'**
  String get thursdayShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'五'**
  String get fridayShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'六'**
  String get saturdayShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'1月'**
  String get janShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'2月'**
  String get febShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'3月'**
  String get marShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'4月'**
  String get aprShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'5月'**
  String get mayShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'6月'**
  String get junShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'7月'**
  String get julShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'8月'**
  String get augShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'9月'**
  String get sepShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'10月'**
  String get octShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'11月'**
  String get novShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'12月'**
  String get decShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'{n}周'**
  String weekUnit(int n);

  ///
  ///
  /// In zh, this message translates to:
  /// **'当前为第{n}周'**
  String currentWeek(int n);

  ///
  ///
  /// In zh, this message translates to:
  /// **'距离开学还有{n}周'**
  String weeksUntilStart(int n);

  ///
  ///
  /// In zh, this message translates to:
  /// **'第{start}-{end}节'**
  String periodRange(int start, int end);

  ///
  ///
  /// In zh, this message translates to:
  /// **'全部课表'**
  String get allSchedules;

  ///
  ///
  /// In zh, this message translates to:
  /// **'上一周'**
  String get previousWeek;

  ///
  ///
  /// In zh, this message translates to:
  /// **'下一周'**
  String get nextWeek;

  ///
  ///
  /// In zh, this message translates to:
  /// **'切换样式'**
  String get switchStyle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'刷新课表'**
  String get refreshSchedule;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课表设置'**
  String get scheduleSettingsTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'选择要查看的课程'**
  String get selectCourse;

  ///
  ///
  /// In zh, this message translates to:
  /// **'编辑课程'**
  String get editCourse;

  ///
  ///
  /// In zh, this message translates to:
  /// **'删除课程'**
  String get deleteCourse;

  ///
  ///
  /// In zh, this message translates to:
  /// **'确认删除'**
  String get confirmDelete;

  ///
  ///
  /// In zh, this message translates to:
  /// **'确定要删除课程\"{name}\"吗？'**
  String confirmDeleteCourseContent(String name);

  ///
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get delete;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程修改成功'**
  String get courseModified;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程删除成功'**
  String get courseDeleted;

  ///
  ///
  /// In zh, this message translates to:
  /// **'删除失败'**
  String get deleteFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'无地点'**
  String get noLocation;

  ///
  ///
  /// In zh, this message translates to:
  /// **'添加课程'**
  String get addCourse;

  ///
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get save;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程名称'**
  String get courseName;

  ///
  ///
  /// In zh, this message translates to:
  /// **'上课地点'**
  String get courseRoom;

  ///
  ///
  /// In zh, this message translates to:
  /// **'授课教师'**
  String get courseTeacher;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程学分'**
  String get courseCredits;

  ///
  ///
  /// In zh, this message translates to:
  /// **'星期几'**
  String get courseWeekday;

  ///
  ///
  /// In zh, this message translates to:
  /// **'开始节次'**
  String get courseStartUnit;

  ///
  ///
  /// In zh, this message translates to:
  /// **'结束节次'**
  String get courseEndUnit;

  ///
  ///
  /// In zh, this message translates to:
  /// **'上课周次'**
  String get courseWeeks;

  ///
  ///
  /// In zh, this message translates to:
  /// **'已选{count}周'**
  String selectedWeeks(int count);

  ///
  ///
  /// In zh, this message translates to:
  /// **'自定义课程'**
  String get customCourses;

  ///
  ///
  /// In zh, this message translates to:
  /// **'{count} 门课程'**
  String customCoursesCount(int count);

  ///
  ///
  /// In zh, this message translates to:
  /// **'暂无自定义课程'**
  String get noCustomCourses;

  ///
  ///
  /// In zh, this message translates to:
  /// **'点击右上角 + 号添加课程'**
  String get noCustomCoursesSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在读取自定义课程'**
  String get readingCustomCourses;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在整理本地保存的课程配置'**
  String get readingCustomCoursesSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程添加成功'**
  String get courseAdded;

  ///
  ///
  /// In zh, this message translates to:
  /// **'成绩与绩点'**
  String get scoresAndGpa;

  ///
  ///
  /// In zh, this message translates to:
  /// **'通过课程'**
  String get passedCourses;

  ///
  ///
  /// In zh, this message translates to:
  /// **'总学分'**
  String get totalCredits;

  ///
  ///
  /// In zh, this message translates to:
  /// **'说明'**
  String get creditInfoTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'这里的学分是按照成绩算出来的，只要没有挂科就OK。教务系统给的一般来说要小于等于这个数'**
  String get creditInfoContent;

  ///
  ///
  /// In zh, this message translates to:
  /// **'没有成绩'**
  String get noScores;

  ///
  ///
  /// In zh, this message translates to:
  /// **'建议刷新或退出重进'**
  String get noScoresSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'刷新数据'**
  String get refreshDataBtn;

  ///
  ///
  /// In zh, this message translates to:
  /// **'前往登录'**
  String get goToLogin;

  ///
  ///
  /// In zh, this message translates to:
  /// **'辅修课程'**
  String get minorCourse;

  ///
  ///
  /// In zh, this message translates to:
  /// **'成绩详情'**
  String get scoreDetail;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程学分'**
  String get courseCreditLabel;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程成绩'**
  String get courseScoreLabel;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程绩点'**
  String get courseGpaLabel;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在获取成绩数据...'**
  String get fetchingScores;

  ///
  ///
  /// In zh, this message translates to:
  /// **'刷新失败，已回退到本地数据'**
  String get refreshFailedFallback;

  ///
  ///
  /// In zh, this message translates to:
  /// **'获取数据超时，请检查网络连接后重试'**
  String get fetchTimeout;

  ///
  ///
  /// In zh, this message translates to:
  /// **'获取数据失败'**
  String get fetchFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请先去登录即可查看成绩'**
  String get pleaseLoginFirst;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在读取缓存并同步教务成绩，网络较慢时可能需要几秒'**
  String get readingScoresSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'是的，在下绩点5.0'**
  String get foolishModeMessage;

  ///
  ///
  /// In zh, this message translates to:
  /// **'{credit} 学分'**
  String creditUnit(String credit);

  ///
  ///
  /// In zh, this message translates to:
  /// **'成绩 {grade}'**
  String gradeLabel(String grade);

  ///
  ///
  /// In zh, this message translates to:
  /// **'绩点 {gpa}'**
  String gpaLabel(String gpa);

  ///
  ///
  /// In zh, this message translates to:
  /// **'{weekRanges}周 每周{weekday} 第{start}-{end}节'**
  String scheduleCourseTime(
    String weekRanges,
    String weekday,
    int start,
    int end,
  );

  ///
  ///
  /// In zh, this message translates to:
  /// **'{start}至{end}年 第{num}学期'**
  String semesterRange(String start, String end, String num);

  ///
  ///
  /// In zh, this message translates to:
  /// **'上'**
  String get semesterAutumnShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'下'**
  String get semesterSpringShort;

  ///
  ///
  /// In zh, this message translates to:
  /// **'大一'**
  String get year1;

  ///
  ///
  /// In zh, this message translates to:
  /// **'大二'**
  String get year2;

  ///
  ///
  /// In zh, this message translates to:
  /// **'大三'**
  String get year3;

  ///
  ///
  /// In zh, this message translates to:
  /// **'大四'**
  String get year4;

  ///
  ///
  /// In zh, this message translates to:
  /// **'大五'**
  String get year5;

  ///
  ///
  /// In zh, this message translates to:
  /// **'大六'**
  String get year6;

  ///
  ///
  /// In zh, this message translates to:
  /// **'大七'**
  String get year7;

  ///
  ///
  /// In zh, this message translates to:
  /// **'大八'**
  String get year8;

  ///
  ///
  /// In zh, this message translates to:
  /// **'大九'**
  String get year9;

  ///
  ///
  /// In zh, this message translates to:
  /// **'大十'**
  String get year10;

  ///
  ///
  /// In zh, this message translates to:
  /// **'登录教务系统'**
  String get loginTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请使用您的账号继续'**
  String get loginSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'学号'**
  String get studentId;

  ///
  ///
  /// In zh, this message translates to:
  /// **'统一身份认证密码'**
  String get password;

  ///
  ///
  /// In zh, this message translates to:
  /// **'忘记密码?'**
  String get forgotPassword;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在登录教务系统'**
  String get loggingIn;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在验证账号并同步课程、成绩等基础数据，首次登录可能需要几秒'**
  String get loggingInSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'用户名和密码不能为空'**
  String get emptyCredentials;

  ///
  ///
  /// In zh, this message translates to:
  /// **'教务系统登录超时，请检查网络连接'**
  String get loginTimeoutEdu;

  ///
  ///
  /// In zh, this message translates to:
  /// **'登录失败，请检查用户名和密码'**
  String get loginFailed;

  /// 统一身份认证密码过期时的登录提示
  ///
  /// In zh, this message translates to:
  /// **'当前密码已过期，请先修改统一身份认证密码。'**
  String get loginPasswordExpired;

  /// 操作过于频繁时的提示
  ///
  /// In zh, this message translates to:
  /// **'操作过于频繁，请稍后重试。'**
  String get tooManyRequests;

  /// 教务接口错误提示
  ///
  /// In zh, this message translates to:
  /// **'请求参数有误，请检查后重试。'**
  String get apiInvalidParameters;

  /// 教务接口错误提示
  ///
  /// In zh, this message translates to:
  /// **'请求的资源不存在。'**
  String get apiResourceNotFound;

  /// 教务接口错误提示
  ///
  /// In zh, this message translates to:
  /// **'没有权限执行此操作。'**
  String get apiForbidden;

  /// 教务接口错误提示
  ///
  /// In zh, this message translates to:
  /// **'需要二次认证'**
  String get apiMfaRequired;

  /// 教务接口错误提示
  ///
  /// In zh, this message translates to:
  /// **'二次认证会话已过期，请重新登录'**
  String get apiMfaSessionExpired;

  /// 教务接口错误提示
  ///
  /// In zh, this message translates to:
  /// **'验证码错误或已过期'**
  String get apiMfaInvalidCode;

  /// 教务接口错误提示
  ///
  /// In zh, this message translates to:
  /// **'当前应用不支持所选的二次认证方式'**
  String get apiMfaMethodUnsupported;

  /// 教务接口错误提示
  ///
  /// In zh, this message translates to:
  /// **'二次认证暂不可用，请稍后重试'**
  String get apiMfaUnavailable;

  ///
  ///
  /// In zh, this message translates to:
  /// **'登录超时，请检查网络连接后重试'**
  String get loginTimeout;

  ///
  ///
  /// In zh, this message translates to:
  /// **'登录成功，但安全存储不可用，下次启动后可能需要重新输入账号密码'**
  String get loginSecurityStorageUnavailable;

  /// 登录页系统类型选择：本科生教务系统
  ///
  /// In zh, this message translates to:
  /// **'本科生'**
  String get undergraduateSystem;

  /// 登录页系统类型选择：研究生教务系统
  ///
  /// In zh, this message translates to:
  /// **'研究生'**
  String get graduateSystem;

  /// 选择研究生系统后的功能范围提示
  ///
  /// In zh, this message translates to:
  /// **'研究生系统当前支持登录与课表查询'**
  String get graduateSystemHint;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在同步数据'**
  String get loadingDefaultTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'网络较慢时可能需要几秒，请稍等一下'**
  String get loadingDefaultSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'出错了'**
  String get errorOccurred;

  ///
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get retry;

  ///
  ///
  /// In zh, this message translates to:
  /// **'加载失败'**
  String get loadFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'暂无数据'**
  String get noData;

  ///
  ///
  /// In zh, this message translates to:
  /// **'确定'**
  String get ok;

  ///
  ///
  /// In zh, this message translates to:
  /// **'上课地点'**
  String get classroom;

  ///
  ///
  /// In zh, this message translates to:
  /// **'授课教师'**
  String get teacherLabel;

  ///
  ///
  /// In zh, this message translates to:
  /// **'上课时间'**
  String get classTime;

  ///
  ///
  /// In zh, this message translates to:
  /// **'上课校区'**
  String get classCampus;

  ///
  ///
  /// In zh, this message translates to:
  /// **'今日课表'**
  String get todayScheduleLabel;

  ///
  ///
  /// In zh, this message translates to:
  /// **'明日课表'**
  String get tomorrowSchedule;

  /// 游客尚未导入课表时显示
  ///
  /// In zh, this message translates to:
  /// **'尚未导入课表'**
  String get scheduleNotImported;

  /// 游客尚未导入课表时显示
  ///
  /// In zh, this message translates to:
  /// **'导入后，即可查看每天的课程、时间和教室。'**
  String get scheduleNotImportedHint;

  /// 游客尚未导入课表时显示
  ///
  /// In zh, this message translates to:
  /// **'导入课表'**
  String get importSchedule;

  ///
  ///
  /// In zh, this message translates to:
  /// **'今天没有课了'**
  String get noCourseToday;

  ///
  ///
  /// In zh, this message translates to:
  /// **'好好休息会儿吧，学一天累死个人'**
  String get noCourseTodaySubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'显示明天的课表'**
  String get showTomorrowSchedule;

  ///
  ///
  /// In zh, this message translates to:
  /// **'再按一次退出应用'**
  String get doubleTapExit;

  ///
  ///
  /// In zh, this message translates to:
  /// **'已复制: {text}'**
  String copySuccess(String text);

  ///
  ///
  /// In zh, this message translates to:
  /// **'复制文本'**
  String get copyTooltip;

  ///
  ///
  /// In zh, this message translates to:
  /// **'页面设置'**
  String get pageSettings;

  ///
  ///
  /// In zh, this message translates to:
  /// **'显示校车磁贴'**
  String get showBusTile;

  ///
  ///
  /// In zh, this message translates to:
  /// **'在首页显示最近的班车信息'**
  String get showBusTileSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'添加到首页'**
  String get addToHome;

  ///
  ///
  /// In zh, this message translates to:
  /// **'在首页显示电费磁贴'**
  String get showElectricityTile;

  ///
  ///
  /// In zh, this message translates to:
  /// **'电费充值'**
  String get electricityRecharge;

  ///
  ///
  /// In zh, this message translates to:
  /// **'跳转至微信进行电费充值'**
  String get electricityRechargeSubtitle;

  /// 饭卡磁贴直接打开支付码的开关标题
  ///
  /// In zh, this message translates to:
  /// **'进入磁贴直接展示支付码'**
  String get paymentTileOpenQrCode;

  /// 饭卡磁贴直接打开支付码的说明
  ///
  /// In zh, this message translates to:
  /// **'点击首页饭卡磁贴时直接打开支付码'**
  String get paymentTileOpenQrCodeSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'显示饭卡磁贴'**
  String get showPaymentTile;

  ///
  ///
  /// In zh, this message translates to:
  /// **'在首页显示余额概览'**
  String get showPaymentTileSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'更改'**
  String get change;

  ///
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get edit;

  ///
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get done;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在读取待办事务'**
  String get readingTodos;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在加载本地待办列表与提醒状态'**
  String get readingTodosSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'当前没有待办事务'**
  String get noTodos;

  ///
  ///
  /// In zh, this message translates to:
  /// **'点击右上角添加待办事项'**
  String get noTodosSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'截止日期: {date}'**
  String deadlineLabel(String date);

  ///
  ///
  /// In zh, this message translates to:
  /// **'无'**
  String get noDeadline;

  ///
  ///
  /// In zh, this message translates to:
  /// **'添加'**
  String get add;

  ///
  ///
  /// In zh, this message translates to:
  /// **'近期考试'**
  String get upcomingExams;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在加载考试信息'**
  String get loadingExams;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在同步近期考试安排、考场和座位信息'**
  String get loadingExamsSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'最近没有考试'**
  String get noExams;

  ///
  ///
  /// In zh, this message translates to:
  /// **'说不定刷新一下就有了'**
  String get noExamsSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'考试时间'**
  String get examTime;

  ///
  ///
  /// In zh, this message translates to:
  /// **'考试地点'**
  String get examLocation;

  ///
  ///
  /// In zh, this message translates to:
  /// **'座位号'**
  String get seatNumber;

  ///
  ///
  /// In zh, this message translates to:
  /// **'座位号 {seat}'**
  String seatNumberLabel(String seat);

  ///
  ///
  /// In zh, this message translates to:
  /// **'未登录，请先登录'**
  String get examNotLoggedIn;

  ///
  ///
  /// In zh, this message translates to:
  /// **'认证失败，请重新登录'**
  String get examAuthFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'获取考试信息失败，轻点重试'**
  String get examFetchFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'快捷功能'**
  String get quickFeatures;

  ///
  ///
  /// In zh, this message translates to:
  /// **'暂无快捷功能'**
  String get noQuickFeatures;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请在编辑模式中添加'**
  String get noQuickFeaturesSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'更多功能'**
  String get moreFeatures;

  ///
  ///
  /// In zh, this message translates to:
  /// **'导入到日历'**
  String get scheduleWidgetTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'订阅链接'**
  String get subscriptionLink;

  ///
  ///
  /// In zh, this message translates to:
  /// **'复制成功!'**
  String get copiedSuccess;

  ///
  ///
  /// In zh, this message translates to:
  /// **'不会导入？'**
  String get howToImport;

  ///
  ///
  /// In zh, this message translates to:
  /// **'自定义课程管理'**
  String get customCourseManage;

  ///
  ///
  /// In zh, this message translates to:
  /// **'显示课表网格线'**
  String get showCourseGrid;

  ///
  ///
  /// In zh, this message translates to:
  /// **'无背景'**
  String get noBackground;

  ///
  ///
  /// In zh, this message translates to:
  /// **'自定义图片'**
  String get customImage;

  ///
  ///
  /// In zh, this message translates to:
  /// **'未选择图片'**
  String get noImageSelected;

  ///
  ///
  /// In zh, this message translates to:
  /// **'没有找到日历应用，请手动导入'**
  String get noCalendarApp;

  ///
  ///
  /// In zh, this message translates to:
  /// **'无法打开日历应用'**
  String get cannotOpenCalendar;

  ///
  ///
  /// In zh, this message translates to:
  /// **'背景图片设置成功'**
  String get bgImageSetSuccess;

  ///
  ///
  /// In zh, this message translates to:
  /// **'选择图片失败'**
  String get selectImageFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'添加日历订阅'**
  String get addCalendarSub;

  ///
  ///
  /// In zh, this message translates to:
  /// **'明白了'**
  String get understand;

  ///
  ///
  /// In zh, this message translates to:
  /// **'日历订阅'**
  String get calendarSubscription;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课表管理'**
  String get scheduleManagement;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课表背景'**
  String get scheduleBackground;

  ///
  ///
  /// In zh, this message translates to:
  /// **'忽略课程'**
  String get ignoreCourses;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在加载课表'**
  String get loadingSchedule;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在读取课程、偏好设置和背景配置'**
  String get loadingScheduleSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在更新课表...'**
  String get updatingSchedule;

  ///
  ///
  /// In zh, this message translates to:
  /// **'更新完成'**
  String get updateComplete;

  ///
  ///
  /// In zh, this message translates to:
  /// **'更新超时，请检查网络连接后重试'**
  String get updateTimeout;

  /// 课表更新失败提示
  ///
  /// In zh, this message translates to:
  /// **'更新失败'**
  String get updateFailed;

  /// 课表更新失败并回退本地数据时的提示
  ///
  /// In zh, this message translates to:
  /// **'更新失败，当前显示本地数据'**
  String get updateFailedShowingLocal;

  ///
  ///
  /// In zh, this message translates to:
  /// **'链接已复制到剪贴板'**
  String get linkCopiedToClipboard;

  ///
  ///
  /// In zh, this message translates to:
  /// **'本周'**
  String get currentWeekLabel;

  ///
  ///
  /// In zh, this message translates to:
  /// **'第{n}节'**
  String periodUnit(int n);

  ///
  ///
  /// In zh, this message translates to:
  /// **'您的设备似乎没有应用可以直接处理日历订阅。请按照以下步骤手动添加:'**
  String get calendarGuidanceIntro;

  ///
  ///
  /// In zh, this message translates to:
  /// **'1. 打开您的日历应用'**
  String get calendarGuidanceStep1;

  ///
  ///
  /// In zh, this message translates to:
  /// **'2. 找到\"添加日历\"或\"订阅\"选项'**
  String get calendarGuidanceStep2;

  ///
  ///
  /// In zh, this message translates to:
  /// **'3. 选择\"通过URL添加\"或类似选项'**
  String get calendarGuidanceStep3;

  ///
  ///
  /// In zh, this message translates to:
  /// **'4. 粘贴以下链接:'**
  String get calendarGuidanceStep4;

  ///
  ///
  /// In zh, this message translates to:
  /// **'注意: 不同的日历应用可能有不同的添加步骤。如果您遇到困难，请查阅您的日历应用帮助文档。'**
  String get calendarGuidanceNote;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在读取账号信息'**
  String get profileReading;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在同步本地登录状态和个人资料入口，请稍等一下'**
  String get profileReadingSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'校园工具箱'**
  String get campusNavigation;

  /// Section heading on the profile page
  ///
  /// In zh, this message translates to:
  /// **'校园服务'**
  String get profileCampusServices;

  /// Section heading on the profile page
  ///
  /// In zh, this message translates to:
  /// **'教务'**
  String get profileAcademics;

  /// Section heading on the profile page
  ///
  /// In zh, this message translates to:
  /// **'设置与支持'**
  String get profileSettingsAndSupport;

  ///
  ///
  /// In zh, this message translates to:
  /// **'设置与关于'**
  String get settingsAbout;

  ///
  ///
  /// In zh, this message translates to:
  /// **'培养方案'**
  String get programLabel;

  ///
  ///
  /// In zh, this message translates to:
  /// **'校园地图'**
  String get campusMap;

  ///
  ///
  /// In zh, this message translates to:
  /// **'帮助'**
  String get help;

  ///
  ///
  /// In zh, this message translates to:
  /// **'教务系统账号'**
  String get academicAccount;

  ///
  ///
  /// In zh, this message translates to:
  /// **'游客'**
  String get guest;

  ///
  ///
  /// In zh, this message translates to:
  /// **'游客模式'**
  String get guestMode;

  ///
  ///
  /// In zh, this message translates to:
  /// **'登录后可使用完整功能'**
  String get guestModeSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在同步学业信息'**
  String get syncingAcademic;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在读取学分与个人信息卡片'**
  String get syncingAcademicSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'登录教务系统'**
  String get loginEduSystem;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在加载培养方案'**
  String get programLoading;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在整理学期课程结构和课程类别，请稍等一下'**
  String get programLoadingSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'加载失败'**
  String get programLoadFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'暂无数据'**
  String get programNoData;

  ///
  ///
  /// In zh, this message translates to:
  /// **'刷新失败，当前展示的是上次同步的培养方案'**
  String get programRefreshFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在加载导航链接'**
  String get linkLoading;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在整理常用站点与分类入口'**
  String get linkLoadingSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'加载失败'**
  String get linkLoadFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'暂无导航数据'**
  String get linkNoData;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请重新进入此页，或检查当前网络'**
  String get linkNoDataSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在同步饭卡余额'**
  String get paymentLoading;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在获取最新流水，请稍候...'**
  String get paymentLoadingSubtitle;

  /// 饭卡查询用的可选密码标题
  ///
  /// In zh, this message translates to:
  /// **'饭卡密码'**
  String get paymentPasswordTitle;

  /// 饭卡密码输入说明
  ///
  /// In zh, this message translates to:
  /// **'可选，留空则按默认方式查询'**
  String get paymentPasswordSubtitle;

  /// 保存饭卡密码并立即刷新
  ///
  /// In zh, this message translates to:
  /// **'保存并刷新'**
  String get paymentSaveAndRefresh;

  /// 从支付码页面返回饭卡详情的底部按钮
  ///
  /// In zh, this message translates to:
  /// **'返回到饭卡页面'**
  String get returnToPaymentPage;

  /// 校园卡离线支付二维码标题
  ///
  /// In zh, this message translates to:
  /// **'支付码'**
  String get paymentQrCode;

  /// 支付码入口与页面的说明
  ///
  /// In zh, this message translates to:
  /// **'向扫码设备出示此码即可完成消费'**
  String get paymentQrCodeSubtitle;

  /// 支付码加载中的提示
  ///
  /// In zh, this message translates to:
  /// **'正在生成支付码'**
  String get paymentQrCodeLoading;

  /// 支付码自动刷新倒计时
  ///
  /// In zh, this message translates to:
  /// **'{seconds} 秒后自动刷新'**
  String paymentQrCodeAutoRefresh(int seconds);

  /// 支付码获取失败提示
  ///
  /// In zh, this message translates to:
  /// **'支付码获取失败，请稍后重试'**
  String get paymentQrCodeError;

  ///
  ///
  /// In zh, this message translates to:
  /// **'校园一卡通'**
  String get campusCard;

  ///
  ///
  /// In zh, this message translates to:
  /// **'当前余额'**
  String get currentBalance;

  ///
  ///
  /// In zh, this message translates to:
  /// **'最近交易'**
  String get recentTransactions;

  ///
  ///
  /// In zh, this message translates to:
  /// **'支付'**
  String get paymentFilter;

  ///
  ///
  /// In zh, this message translates to:
  /// **'消费'**
  String get consumptionFilter;

  ///
  ///
  /// In zh, this message translates to:
  /// **'充值'**
  String get rechargeFilter;

  ///
  ///
  /// In zh, this message translates to:
  /// **'无饭卡数据'**
  String get noCardData;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请登录教务处账号以查看余额和交易流水'**
  String get noCardDataSubtitle;

  /// 出发站
  ///
  /// In zh, this message translates to:
  /// **'出发站'**
  String get busDepartureStation;

  /// 发车时刻
  ///
  /// In zh, this message translates to:
  /// **'发车时刻'**
  String get busTimetable;

  /// 所选出发站的班次数量
  ///
  /// In zh, this message translates to:
  /// **'{count} 班'**
  String busTripCount(int count);

  /// 今天
  ///
  /// In zh, this message translates to:
  /// **'今天'**
  String get busDateToday;

  /// 明天
  ///
  /// In zh, this message translates to:
  /// **'明天'**
  String get busDateTomorrow;

  /// 所选日期暂无校车班次
  ///
  /// In zh, this message translates to:
  /// **'所选日期暂无校车班次'**
  String get busNoTripsOnDate;

  /// 该出发站当天无班次
  ///
  /// In zh, this message translates to:
  /// **'该出发站当天无班次'**
  String get busNoTripsFromStation;

  /// 可切换日期查看其他班次
  ///
  /// In zh, this message translates to:
  /// **'可切换日期查看其他班次'**
  String get busSwitchDateHint;

  /// 可切换出发站或日期
  ///
  /// In zh, this message translates to:
  /// **'可切换出发站或日期'**
  String get busSwitchStationOrDateHint;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在获取校车班次'**
  String get busLoading;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在按日期整理两校区往返班车信息'**
  String get busLoadingSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'今天没有车了'**
  String get noBusToday;

  ///
  ///
  /// In zh, this message translates to:
  /// **'明天再来吧'**
  String get noBusTodaySubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'出发时间'**
  String get departureTime;

  ///
  ///
  /// In zh, this message translates to:
  /// **'终点站'**
  String get destination;

  ///
  ///
  /// In zh, this message translates to:
  /// **'预计到达'**
  String get estimatedArrival;

  ///
  ///
  /// In zh, this message translates to:
  /// **'班次信息'**
  String get busInfo;

  ///
  ///
  /// In zh, this message translates to:
  /// **'出发'**
  String get departure;

  ///
  ///
  /// In zh, this message translates to:
  /// **'到达'**
  String get arrival;

  ///
  ///
  /// In zh, this message translates to:
  /// **'未知'**
  String get unknown;

  ///
  ///
  /// In zh, this message translates to:
  /// **'已复制到剪贴板'**
  String get copiedToClipboard;

  ///
  ///
  /// In zh, this message translates to:
  /// **'当前余额'**
  String get electricityBalance;

  ///
  ///
  /// In zh, this message translates to:
  /// **'暂无数据'**
  String get electricityNoData;

  ///
  ///
  /// In zh, this message translates to:
  /// **'余额不足，请及时充值'**
  String get electricityLowBalance;

  ///
  ///
  /// In zh, this message translates to:
  /// **'余额充足'**
  String get electricitySufficient;

  ///
  ///
  /// In zh, this message translates to:
  /// **'点击右上角添加电费数据'**
  String get electricityAddTip;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在刷新用电趋势'**
  String get electricityLoading;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在读取最新电费记录'**
  String get electricityLoadingSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'没有用电明细'**
  String get noUsageDetails;

  ///
  ///
  /// In zh, this message translates to:
  /// **'刷新后会在这里展示每小时花费'**
  String get noUsageDetailsSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'用电花费'**
  String get electricityCost;

  ///
  ///
  /// In zh, this message translates to:
  /// **'近{n}天'**
  String lastNDays(int n);

  ///
  ///
  /// In zh, this message translates to:
  /// **'总计花费'**
  String get totalCost;

  ///
  ///
  /// In zh, this message translates to:
  /// **'今日花费'**
  String get todayCost;

  ///
  ///
  /// In zh, this message translates to:
  /// **'日均花费'**
  String get avgDailyCost;

  ///
  ///
  /// In zh, this message translates to:
  /// **'峰值时段'**
  String get peakHours;

  ///
  ///
  /// In zh, this message translates to:
  /// **'每小时明细'**
  String get hourlyDetails;

  ///
  ///
  /// In zh, this message translates to:
  /// **'低余额订阅'**
  String get lowBalanceSub;

  ///
  ///
  /// In zh, this message translates to:
  /// **'当余额低于阈值时...'**
  String get lowBalanceSubDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'先添加电费页面后...'**
  String get addElectricityFirst;

  ///
  ///
  /// In zh, this message translates to:
  /// **'还没有电费数据'**
  String get noElectricityData;

  ///
  ///
  /// In zh, this message translates to:
  /// **'先在本页绑定宿舍电费链接...'**
  String get noElectricityDataSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'已开启低余额提醒'**
  String get lowBalanceEnabled;

  ///
  ///
  /// In zh, this message translates to:
  /// **'添加低余额提醒'**
  String get addLowBalanceAlert;

  ///
  ///
  /// In zh, this message translates to:
  /// **'删除订阅'**
  String get deleteSubscription;

  ///
  ///
  /// In zh, this message translates to:
  /// **'取消当前邮箱的低余额提醒...'**
  String get deleteSubDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'电费管理'**
  String get electricityManagement;

  ///
  ///
  /// In zh, this message translates to:
  /// **'选择要执行的操作'**
  String get chooseAction;

  ///
  ///
  /// In zh, this message translates to:
  /// **'更换房间'**
  String get changeRoom;

  ///
  ///
  /// In zh, this message translates to:
  /// **'获取电费'**
  String get getElectricity;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请打开建大财务处电费详情页面，复制页面URL并粘贴到下方输入框'**
  String get electricityUrlPrompt;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请输入完整的电费链接'**
  String get electricityUrlInvalid;

  ///
  ///
  /// In zh, this message translates to:
  /// **'电费链接已过期，请从微信重新复制'**
  String get electricityUrlExpired;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请输入URL'**
  String get urlPlaceholder;

  ///
  ///
  /// In zh, this message translates to:
  /// **'添加低余额提醒'**
  String get createLowBalanceAlert;

  ///
  ///
  /// In zh, this message translates to:
  /// **'系统会使用当前绑定的宿舍电费页面，在余额低于设定阈值时发送邮件提醒。'**
  String get lowBalanceAlertDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'提醒邮箱'**
  String get remindEmail;

  ///
  ///
  /// In zh, this message translates to:
  /// **'提醒邮箱'**
  String get remindEmailPlaceholder;

  ///
  ///
  /// In zh, this message translates to:
  /// **'提醒阈值，例如 10'**
  String get remindThreshold;

  ///
  ///
  /// In zh, this message translates to:
  /// **'提醒阈值，例如 10'**
  String get remindThresholdPlaceholder;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请输入提醒邮箱'**
  String get pleaseEnterEmail;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请输入有效的邮箱地址'**
  String get pleaseEnterValidEmail;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请输入大于 0 的提醒阈值'**
  String get pleaseEnterThreshold;

  ///
  ///
  /// In zh, this message translates to:
  /// **'低余额提醒已创建'**
  String get lowBalanceAlertCreated;

  ///
  ///
  /// In zh, this message translates to:
  /// **'创建电费订阅失败'**
  String get createSubFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'当前邮箱 {email} 低于 {threshold} 元时提醒'**
  String currentSubInfo(String email, String threshold);

  ///
  ///
  /// In zh, this message translates to:
  /// **'设置阈值后，余额低于该金额时将通过邮箱提醒'**
  String get subSetupHint;

  ///
  ///
  /// In zh, this message translates to:
  /// **'提醒邮箱'**
  String get remindEmailLabel;

  ///
  ///
  /// In zh, this message translates to:
  /// **'未设置'**
  String get notSet;

  ///
  ///
  /// In zh, this message translates to:
  /// **'提醒阈值'**
  String get remindThresholdLabel;

  ///
  ///
  /// In zh, this message translates to:
  /// **'知道了'**
  String get gotIt;

  ///
  ///
  /// In zh, this message translates to:
  /// **'当前没有可删除的订阅'**
  String get noSubToDelete;

  ///
  ///
  /// In zh, this message translates to:
  /// **'删除订阅'**
  String get deleteSubTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'确定要删除当前的低余额订阅吗？'**
  String get deleteSubConfirmContent;

  ///
  ///
  /// In zh, this message translates to:
  /// **'低余额提醒已删除'**
  String get lowBalanceAlertDeleted;

  ///
  ///
  /// In zh, this message translates to:
  /// **'删除电费订阅失败'**
  String get deleteSubFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'加载电费订阅失败'**
  String get electricitySubLoadFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'订阅内容'**
  String get subscriptionDetail;

  ///
  ///
  /// In zh, this message translates to:
  /// **'创建'**
  String get create;

  ///
  ///
  /// In zh, this message translates to:
  /// **'暂不支持Web版'**
  String get webNotSupported;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请使用其他版本'**
  String get webNotSupportedSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'重新排序失败'**
  String get reorderFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'搜索地点或建筑...'**
  String get searchLocation;

  ///
  ///
  /// In zh, this message translates to:
  /// **'搜索...'**
  String get search;

  ///
  ///
  /// In zh, this message translates to:
  /// **'建筑介绍'**
  String get buildingIntro;

  ///
  ///
  /// In zh, this message translates to:
  /// **'具体位置'**
  String get specificLocation;

  ///
  ///
  /// In zh, this message translates to:
  /// **'开源许可证'**
  String get licenseTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在读取许可证'**
  String get licenseLoading;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在加载应用附带的开源协议文本'**
  String get licenseLoadingSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'无法加载许可证文件'**
  String get licenseLoadFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'功能介绍'**
  String get helpFeaturesTab;

  ///
  ///
  /// In zh, this message translates to:
  /// **'使用说明'**
  String get helpInstructionsTab;

  ///
  ///
  /// In zh, this message translates to:
  /// **'注意事项'**
  String get helpNotesTab;

  ///
  ///
  /// In zh, this message translates to:
  /// **'首页'**
  String get helpFeatureHome;

  ///
  ///
  /// In zh, this message translates to:
  /// **'查看课程、待办和考试等信息'**
  String get helpFeatureHomeDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程表'**
  String get helpFeatureSchedule;

  ///
  ///
  /// In zh, this message translates to:
  /// **'查看和管理课表，支持多课表及导出到日历'**
  String get helpFeatureScheduleDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'成绩查询'**
  String get helpFeatureScore;

  ///
  ///
  /// In zh, this message translates to:
  /// **'查看学期成绩单、绩点计算和分析'**
  String get helpFeatureScoreDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'个人资料'**
  String get helpFeatureProfile;

  ///
  ///
  /// In zh, this message translates to:
  /// **'展示学号、姓名、学院等个人信息'**
  String get helpFeatureProfileDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'校园巴士'**
  String get helpFeatureBus;

  ///
  ///
  /// In zh, this message translates to:
  /// **'查看校区间班车时刻表和路线信息'**
  String get helpFeatureBusDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'培养方案'**
  String get helpFeatureProgram;

  ///
  ///
  /// In zh, this message translates to:
  /// **'显示专业培养计划和学分要求'**
  String get helpFeatureProgramDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'电费查询'**
  String get helpFeatureElectricity;

  ///
  ///
  /// In zh, this message translates to:
  /// **'绑定宿舍电费页面，查看余额并设置邮件提醒'**
  String get helpFeatureElectricityDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'饭卡消费'**
  String get helpFeaturePayment;

  ///
  ///
  /// In zh, this message translates to:
  /// **'查看饭卡余额、交易记录和支付码'**
  String get helpFeaturePaymentDesc;

  /// 校园地图功能说明
  ///
  /// In zh, this message translates to:
  /// **'查看校园地图'**
  String get helpFeatureMapDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'常用链接'**
  String get helpFeatureLinks;

  ///
  ///
  /// In zh, this message translates to:
  /// **'收集教务系统等常用工具链接'**
  String get helpFeatureLinksDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'登录与账户'**
  String get helpInstructionLogin;

  ///
  ///
  /// In zh, this message translates to:
  /// **'进入「我的」选择登录，填写教务系统账号和密码。也可先以游客身份使用；部分功能和数据取决于学校及账号类型。'**
  String get helpInstructionLoginDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程管理'**
  String get helpInstructionCourse;

  ///
  ///
  /// In zh, this message translates to:
  /// **'在课表页左右滑动切换周次，点击课程查看详情。游客可点击导入按钮，选择适配仓库或输入教务网址，登录后进入课表页面，再执行导入。'**
  String get helpInstructionCourseDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'日程提醒'**
  String get helpInstructionReminder;

  ///
  ///
  /// In zh, this message translates to:
  /// **'在设置中开启课程提醒并选择提前时间；按系统提示允许通知。Android 用户还可检查课程提醒相关权限和后台运行设置。'**
  String get helpInstructionReminderDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'数据同步'**
  String get helpInstructionSync;

  ///
  ///
  /// In zh, this message translates to:
  /// **'教务数据及校园服务需要网络和相应登录状态。在课表、成绩等页面使用刷新按钮；若更新失败，可检查网络和登录状态后重试。'**
  String get helpInstructionSyncDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'桌面小组件'**
  String get helpInstructionWidget;

  ///
  ///
  /// In zh, this message translates to:
  /// **'在手机桌面长按，选择添加小组件，搜索「光序」并选择课表样式。iOS 需手动添加；可用样式和权限要求因平台而异。'**
  String get helpInstructionWidgetDesc;

  /// 帮助页操作说明
  ///
  /// In zh, this message translates to:
  /// **'在课表页打开设置，若显示日历订阅，可复制订阅链接或打开日历应用完成添加。该功能依学校和平台提供。'**
  String get helpInstructionCalendarDesc;

  /// 帮助页操作说明
  ///
  /// In zh, this message translates to:
  /// **'进入电费页面，点击添加并粘贴宿舍电费详情页网址。绑定后可查看余额，并填写邮箱和阈值设置低余额提醒。'**
  String get helpInstructionElectricityDesc;

  /// 帮助页操作说明
  ///
  /// In zh, this message translates to:
  /// **'在「设置」→「光序 MCP」查看服务地址、配置访问令牌，并复制配置到支持 MCP 的 AI 客户端。请妥善保管令牌。'**
  String get helpInstructionMcpDesc;

  /// 帮助页：通过版本信息长按上下文菜单开启、访问和关闭开发者模式的操作说明
  ///
  /// In zh, this message translates to:
  /// **'进入「我的」→「设置」，长按版本信息，在弹出的菜单中点击「开发者模式」开启。开启后返回设置，点击「开发者模式」即可查看当前数据、搜索、复制或导出脱敏快照；可在开发者模式页面关闭。'**
  String get helpInstructionDeveloperModeDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请保持应用更新以获得最新功能和修复'**
  String get helpNoteUpdate;

  ///
  ///
  /// In zh, this message translates to:
  /// **'数据不准确或加载失败时，先检查网络、学校和登录状态，再在对应页面刷新。部分服务可能暂不可用或因学校而异。'**
  String get helpNoteData;

  ///
  ///
  /// In zh, this message translates to:
  /// **'在「设置」→「意见反馈」填写问题和联系方式，可附上截图后提交；描述操作步骤和错误现象有助于排查。'**
  String get helpNoteFeedback;

  ///
  ///
  /// In zh, this message translates to:
  /// **'了解个人信息的处理方式，请查看设置中的隐私协议'**
  String get helpNotePrivacy;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在维护！'**
  String get underMaintenanceTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'我们目前正在进行定期维护。请稍后再查看。感谢您的耐心等待。'**
  String get underMaintenanceDescription;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在读取饭卡'**
  String get readingPaymentCard;

  ///
  ///
  /// In zh, this message translates to:
  /// **'余额不足'**
  String get lowBalance;

  ///
  ///
  /// In zh, this message translates to:
  /// **'饭卡余额'**
  String get campusCardBalance;

  ///
  ///
  /// In zh, this message translates to:
  /// **'点击查看'**
  String get tapToView;

  ///
  ///
  /// In zh, this message translates to:
  /// **'点击订阅'**
  String get tapToSubscribe;

  ///
  ///
  /// In zh, this message translates to:
  /// **'草堂'**
  String get campusCaoTang;

  ///
  ///
  /// In zh, this message translates to:
  /// **'雁塔'**
  String get campusYanTa;

  ///
  ///
  /// In zh, this message translates to:
  /// **'刷新失败，当前显示上次结果'**
  String get busRefreshStale;

  ///
  ///
  /// In zh, this message translates to:
  /// **'{h}小时 {m}分钟'**
  String arrivalStationTime(String h, String m);

  ///
  ///
  /// In zh, this message translates to:
  /// **'主图书馆'**
  String get poiMainLibrary;

  ///
  ///
  /// In zh, this message translates to:
  /// **'24小时开放自习室'**
  String get poiMainLibraryDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'草堂校区北门'**
  String get poiCaoTangNorthGate;

  ///
  ///
  /// In zh, this message translates to:
  /// **'学校主入口'**
  String get poiCaoTangNorthGateDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'雁塔校区东门'**
  String get poiYanTaEastGate;

  ///
  ///
  /// In zh, this message translates to:
  /// **'历史悠久的老校区入口'**
  String get poiYanTaEastGateDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'快捷功能'**
  String get shortcuts;

  ///
  ///
  /// In zh, this message translates to:
  /// **'更多功能'**
  String get moreFunctions;

  ///
  ///
  /// In zh, this message translates to:
  /// **'暂无快捷功能'**
  String get noShortcuts;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请在编辑模式中添加'**
  String get addInEditMode;

  ///
  ///
  /// In zh, this message translates to:
  /// **'教务系统'**
  String get eduSystem;

  ///
  ///
  /// In zh, this message translates to:
  /// **'HTML导入'**
  String get htmlImport;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请粘贴课表HTML代码'**
  String get pasteHtmlHint;

  ///
  ///
  /// In zh, this message translates to:
  /// **'解析预览'**
  String get parseAndPreview;

  ///
  ///
  /// In zh, this message translates to:
  /// **'导入课程'**
  String get importCourses;

  ///
  ///
  /// In zh, this message translates to:
  /// **'解析结果'**
  String get parseResult;

  ///
  ///
  /// In zh, this message translates to:
  /// **'未解析到课程'**
  String get noCoursesParsed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'搜索学校…'**
  String get searchSchool;

  ///
  ///
  /// In zh, this message translates to:
  /// **'基础'**
  String get basicSupport;

  ///
  ///
  /// In zh, this message translates to:
  /// **'高级'**
  String get advancedSupport;

  ///
  ///
  /// In zh, this message translates to:
  /// **'当前学校不支持此功能'**
  String get schoolNotSupported;

  ///
  ///
  /// In zh, this message translates to:
  /// **'切换学校'**
  String get switchSchool;

  ///
  ///
  /// In zh, this message translates to:
  /// **'选择学校'**
  String get selectSchool;

  ///
  ///
  /// In zh, this message translates to:
  /// **'或输入自定义网址'**
  String get enterCustomUrl;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请输入网址'**
  String get urlHint;

  /// 从拾光适配仓库导入课表的入口
  ///
  /// In zh, this message translates to:
  /// **'适配仓库导入'**
  String get warehouseImport;

  /// 适配仓库导入页顶部的操作提示
  ///
  /// In zh, this message translates to:
  /// **'登录教务系统并进入课表页面后，点击下方按钮导入'**
  String get warehouseImportHint;

  /// 学校选择页的说明
  ///
  /// In zh, this message translates to:
  /// **'选择学校后打开教务系统；登录并进入课表页面，再点击「开始导入」'**
  String get warehouseSelectSchoolHint;

  /// WebView 导入按钮
  ///
  /// In zh, this message translates to:
  /// **'开始导入'**
  String get startImport;

  /// 一个学校有多个适配器时的选择标题
  ///
  /// In zh, this message translates to:
  /// **'选择适配器'**
  String get selectAdapter;

  /// 适配仓库索引下载中
  ///
  /// In zh, this message translates to:
  /// **'正在加载学校列表…'**
  String get loadingSchoolList;

  /// 适配仓库索引加载失败
  ///
  /// In zh, this message translates to:
  /// **'适配仓库暂不可用，请检查网络后重试'**
  String get warehouseRepositoryUnavailable;

  /// 搜索/筛选结果为空
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的学校'**
  String get warehouseNoSchoolFound;

  /// 适配器执行失败或超时
  ///
  /// In zh, this message translates to:
  /// **'导入失败'**
  String get warehouseImportFailed;

  /// 适配器执行中的按钮文案
  ///
  /// In zh, this message translates to:
  /// **'正在导入…'**
  String get warehouseImportInProgress;

  /// WebView 尚未注入 bridge 时点击导入
  ///
  /// In zh, this message translates to:
  /// **'页面尚未加载完成，请稍后再试'**
  String get pageNotReady;

  /// 强制重新拉取索引和适配器脚本
  ///
  /// In zh, this message translates to:
  /// **'刷新适配仓库'**
  String get refreshRepository;

  /// 适配器类别筛选：全部
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get warehouseCategoryAll;

  /// 适配器类别筛选：本科/专科
  ///
  /// In zh, this message translates to:
  /// **'本科/专科'**
  String get warehouseCategoryUndergrad;

  /// 适配器类别筛选：研究生
  ///
  /// In zh, this message translates to:
  /// **'研究生'**
  String get warehouseCategoryPostgrad;

  /// 适配器类别筛选：通用工具
  ///
  /// In zh, this message translates to:
  /// **'通用工具'**
  String get warehouseCategoryTools;

  /// 适配仓库导入成功
  ///
  /// In zh, this message translates to:
  /// **'已导入 {count} 门课程'**
  String warehouseImportSuccess(int count);

  /// 学校列表底部计数
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 所学校'**
  String warehouseSchoolCount(int count);

  /// 学校列表底部的索引版本
  ///
  /// In zh, this message translates to:
  /// **'仓库版本 {version}'**
  String warehouseVersion(String version);

  ///
  ///
  /// In zh, this message translates to:
  /// **'ICP备案号'**
  String get icp;

  ///
  ///
  /// In zh, this message translates to:
  /// **'光序 MCP'**
  String get mcpTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'在 AI 客户端中接入光序数据'**
  String get mcpSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'服务'**
  String get mcpServerSection;

  ///
  ///
  /// In zh, this message translates to:
  /// **'服务地址'**
  String get mcpServerAddress;

  ///
  ///
  /// In zh, this message translates to:
  /// **'配置'**
  String get mcpConfigSection;

  ///
  ///
  /// In zh, this message translates to:
  /// **'将以下内容粘贴到支持 MCP 的客户端'**
  String get mcpConfigSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'复制 JSON 配置'**
  String get mcpCopyJson;

  ///
  ///
  /// In zh, this message translates to:
  /// **'复制 Claude Code 命令'**
  String get mcpCopyCli;

  ///
  ///
  /// In zh, this message translates to:
  /// **'连通性'**
  String get mcpConnectionSection;

  ///
  ///
  /// In zh, this message translates to:
  /// **'测试连接'**
  String get mcpTestConnection;

  ///
  ///
  /// In zh, this message translates to:
  /// **'正在测试连接…'**
  String get mcpTesting;

  ///
  ///
  /// In zh, this message translates to:
  /// **'连接成功'**
  String get mcpTestSuccess;

  ///
  ///
  /// In zh, this message translates to:
  /// **'可用工具（{count}）'**
  String mcpToolCount(int count);

  ///
  ///
  /// In zh, this message translates to:
  /// **'鉴权失败，请检查令牌是否正确'**
  String get mcpErrorAuth;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请求过于频繁，请稍后再试'**
  String get mcpErrorRateLimited;

  ///
  ///
  /// In zh, this message translates to:
  /// **'连接超时或网络不可用'**
  String get mcpErrorNetwork;

  ///
  ///
  /// In zh, this message translates to:
  /// **'服务端暂时不可用，请稍后再试'**
  String get mcpErrorServer;

  ///
  ///
  /// In zh, this message translates to:
  /// **'响应格式异常，无法解析 MCP 服务'**
  String get mcpErrorProtocol;

  /// 隐藏 Android 最近任务卡片
  ///
  /// In zh, this message translates to:
  /// **'在最近任务中隐藏'**
  String get hideFromRecents;

  /// 恢复隐藏失败后取消隐藏最近任务卡片的按钮
  ///
  /// In zh, this message translates to:
  /// **'取消隐藏'**
  String get stopHidingFromRecents;

  /// 恢复隐藏最近任务卡片失败时的重试提示
  ///
  /// In zh, this message translates to:
  /// **'本次未能隐藏最近任务卡片，轻点重试。'**
  String get hideFromRecentsFailed;

  /// 隐藏最近任务卡片的作用和限制
  ///
  /// In zh, this message translates to:
  /// **'隐藏光序卡片，避免误划。仍可从桌面打开，系统仍可能停止后台运行。'**
  String get hideFromRecentsHint;

  ///
  ///
  /// In zh, this message translates to:
  /// **'权限管理'**
  String get permissionManagement;

  ///
  ///
  /// In zh, this message translates to:
  /// **'管理通知、定位等系统权限'**
  String get permissionManagementSubtitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'系统权限'**
  String get permissionSectionTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'光序只会在对应功能需要时申请权限。你可以随时在这里检查授权状态，或前往系统设置调整。'**
  String get permissionIntro;

  ///
  ///
  /// In zh, this message translates to:
  /// **'已授权 {granted}/{total}'**
  String permissionSummary(int granted, int total);

  ///
  ///
  /// In zh, this message translates to:
  /// **'全部权限已授权'**
  String get permissionAllGranted;

  ///
  ///
  /// In zh, this message translates to:
  /// **'已授权'**
  String get permissionStatusGranted;

  ///
  ///
  /// In zh, this message translates to:
  /// **'部分授权'**
  String get permissionStatusLimited;

  ///
  ///
  /// In zh, this message translates to:
  /// **'未授权'**
  String get permissionStatusDenied;

  ///
  ///
  /// In zh, this message translates to:
  /// **'已永久拒绝'**
  String get permissionStatusPermanentlyDenied;

  ///
  ///
  /// In zh, this message translates to:
  /// **'受限制'**
  String get permissionStatusRestricted;

  ///
  ///
  /// In zh, this message translates to:
  /// **'立即授权'**
  String get permissionActionRequest;

  ///
  ///
  /// In zh, this message translates to:
  /// **'前往系统设置'**
  String get permissionActionSettings;

  ///
  ///
  /// In zh, this message translates to:
  /// **'该权限已开启。如需关闭，请前往系统设置手动调整。'**
  String get permissionGrantedContent;

  ///
  ///
  /// In zh, this message translates to:
  /// **'无法获取权限状态，请稍后重试'**
  String get permissionRequestFailed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'刷新状态'**
  String get permissionRefresh;

  ///
  ///
  /// In zh, this message translates to:
  /// **'当前平台无需权限管理'**
  String get permissionNotSupported;

  ///
  ///
  /// In zh, this message translates to:
  /// **'系统权限由操作系统统一管理，你可以在系统设置中查看应用已获得的权限。'**
  String get permissionNotSupportedContent;

  ///
  ///
  /// In zh, this message translates to:
  /// **'权限由系统统一管理，光序不会读取与功能无关的信息。'**
  String get permissionFootnote;

  ///
  ///
  /// In zh, this message translates to:
  /// **'通知'**
  String get permissionNotificationTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'接收课程提醒、调课与成绩更新通知'**
  String get permissionNotificationDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'位置信息'**
  String get permissionLocationTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'在校园地图中显示当前位置并提供路线指引'**
  String get permissionLocationDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'精确闹钟'**
  String get permissionExactAlarmTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'让课程提醒在设定时间准时触发'**
  String get permissionExactAlarmDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'后台运行'**
  String get permissionBatteryTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'保持桌面小组件和课程提醒在后台稳定更新'**
  String get permissionBatteryDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'后台 App 刷新'**
  String get permissionBackgroundRefreshTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'允许应用在后台更新课表与提醒'**
  String get permissionBackgroundRefreshDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课表提醒权限'**
  String get permissionReminderFeatureTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'开启通知、精确闹钟与后台运行，确保课程提醒准时送达'**
  String get permissionReminderFeatureDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程小组件权限'**
  String get permissionWidgetFeatureTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'开启后台运行，确保桌面小组件按时刷新'**
  String get permissionWidgetFeatureDesc;

  ///
  ///
  /// In zh, this message translates to:
  /// **'个性化配置'**
  String get schedulePersonalization;

  ///
  ///
  /// In zh, this message translates to:
  /// **'恢复默认样式设置'**
  String get resetToDefaultStyle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'恢复默认样式'**
  String get resetStyleConfirmTitle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'将重置颜色、文字、边框和尺寸设置，壁纸不会被清除。确定继续吗？'**
  String get resetStyleConfirmMessage;

  ///
  ///
  /// In zh, this message translates to:
  /// **'界面显示'**
  String get sectionInterface;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课表背景壁纸'**
  String get scheduleWallpaper;

  ///
  ///
  /// In zh, this message translates to:
  /// **'未设置（点击选择图片）'**
  String get wallpaperTapHint;

  ///
  ///
  /// In zh, this message translates to:
  /// **'已设置（长按可清除）'**
  String get wallpaperClearHint;

  ///
  ///
  /// In zh, this message translates to:
  /// **'隐藏网格线'**
  String get hideGridLines;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课表页面文字颜色'**
  String get schedulePageTextColor;

  ///
  ///
  /// In zh, this message translates to:
  /// **'网格尺寸'**
  String get sectionGridSize;

  ///
  ///
  /// In zh, this message translates to:
  /// **'格子高度'**
  String get gridHeight;

  ///
  ///
  /// In zh, this message translates to:
  /// **'顶部表头高度'**
  String get topHeaderHeight;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程块配置'**
  String get sectionCourseBlock;

  ///
  ///
  /// In zh, this message translates to:
  /// **'课程块文字颜色'**
  String get courseBlockTextColor;

  ///
  ///
  /// In zh, this message translates to:
  /// **'隐藏授课老师'**
  String get hideTeacher;

  ///
  ///
  /// In zh, this message translates to:
  /// **'文字水平居中'**
  String get textAlignCenterH;

  ///
  ///
  /// In zh, this message translates to:
  /// **'文字垂直居中'**
  String get textAlignCenterV;

  ///
  ///
  /// In zh, this message translates to:
  /// **'边框样式'**
  String get borderStyle;

  ///
  ///
  /// In zh, this message translates to:
  /// **'无'**
  String get borderStyleNone;

  ///
  ///
  /// In zh, this message translates to:
  /// **'实线'**
  String get borderStyleSolid;

  ///
  ///
  /// In zh, this message translates to:
  /// **'虚线'**
  String get borderStyleDashed;

  ///
  ///
  /// In zh, this message translates to:
  /// **'颜色方案'**
  String get sectionColorScheme;

  ///
  ///
  /// In zh, this message translates to:
  /// **'浅色模式颜色池'**
  String get lightColorPool;

  ///
  ///
  /// In zh, this message translates to:
  /// **'深色模式颜色池'**
  String get darkColorPool;

  ///
  ///
  /// In zh, this message translates to:
  /// **'重置颜色'**
  String get resetColor;

  ///
  ///
  /// In zh, this message translates to:
  /// **'跟随主题'**
  String get useTheme;

  ///
  ///
  /// In zh, this message translates to:
  /// **'隐藏节次具体时间'**
  String get hideSectionTime;

  ///
  ///
  /// In zh, this message translates to:
  /// **'隐藏周几下方日期'**
  String get hideDateUnderDay;

  ///
  ///
  /// In zh, this message translates to:
  /// **'时间列宽度'**
  String get timeColumnWidth;

  ///
  ///
  /// In zh, this message translates to:
  /// **'显示课程格开始时间'**
  String get showStartTime;

  ///
  ///
  /// In zh, this message translates to:
  /// **'隐藏上课地点'**
  String get hideLocation;

  ///
  ///
  /// In zh, this message translates to:
  /// **'文字缩放比例'**
  String get fontScale;

  ///
  ///
  /// In zh, this message translates to:
  /// **'圆角半径'**
  String get cornerRadius;

  ///
  ///
  /// In zh, this message translates to:
  /// **'内部填充'**
  String get innerPadding;

  ///
  ///
  /// In zh, this message translates to:
  /// **'外部间距'**
  String get outerPadding;

  ///
  ///
  /// In zh, this message translates to:
  /// **'不透明度'**
  String get opacity;

  ///
  ///
  /// In zh, this message translates to:
  /// **'浅色模式'**
  String get wallpaperEditingLight;

  ///
  ///
  /// In zh, this message translates to:
  /// **'深色模式'**
  String get wallpaperEditingDark;

  ///
  ///
  /// In zh, this message translates to:
  /// **'输入数值'**
  String get inputValue;

  ///
  ///
  /// In zh, this message translates to:
  /// **'更改课程颜色'**
  String get changeCourseColor;

  ///
  ///
  /// In zh, this message translates to:
  /// **'恢复默认颜色'**
  String get resetCourseColor;

  ///
  ///
  /// In zh, this message translates to:
  /// **'颜色主题'**
  String get colorTheme;

  ///
  ///
  /// In zh, this message translates to:
  /// **'自定义主题'**
  String get customThemes;

  ///
  ///
  /// In zh, this message translates to:
  /// **'新建自定义主题'**
  String get newCustomTheme;

  ///
  ///
  /// In zh, this message translates to:
  /// **'复制为自定义主题'**
  String get copyAsCustomTheme;

  ///
  ///
  /// In zh, this message translates to:
  /// **'{name} 副本'**
  String copyThemeName(String name);

  ///
  ///
  /// In zh, this message translates to:
  /// **'编辑颜色'**
  String get editColorPool;

  ///
  ///
  /// In zh, this message translates to:
  /// **'内置主题为只读，复制为自定义主题后可编辑。'**
  String get builtInThemeReadOnly;

  ///
  ///
  /// In zh, this message translates to:
  /// **'输入主题名称'**
  String get colorThemeNameHint;

  ///
  ///
  /// In zh, this message translates to:
  /// **'请输入主题名称'**
  String get colorThemeNameRequired;

  ///
  ///
  /// In zh, this message translates to:
  /// **'该主题名称已存在或为内置主题保留'**
  String get colorThemeNameDuplicate;

  ///
  ///
  /// In zh, this message translates to:
  /// **'主题名称不能超过 {max} 个字符'**
  String colorThemeNameTooLong(int max);

  ///
  ///
  /// In zh, this message translates to:
  /// **'重命名主题'**
  String get renameTheme;

  ///
  ///
  /// In zh, this message translates to:
  /// **'删除主题'**
  String get deleteTheme;

  ///
  ///
  /// In zh, this message translates to:
  /// **'确定删除主题“{name}”吗？正在使用它的颜色池将恢复为默认主题。'**
  String deleteThemeConfirmMessage(String name);

  ///
  ///
  /// In zh, this message translates to:
  /// **'添加颜色'**
  String get addColor;

  ///
  ///
  /// In zh, this message translates to:
  /// **'编辑颜色'**
  String get editColor;

  ///
  ///
  /// In zh, this message translates to:
  /// **'删除颜色'**
  String get deleteColor;

  ///
  ///
  /// In zh, this message translates to:
  /// **'至少保留一种颜色'**
  String get minOneColorHint;

  ///
  ///
  /// In zh, this message translates to:
  /// **'最多 {max} 种颜色'**
  String maxColorLimitHint(int max);

  ///
  ///
  /// In zh, this message translates to:
  /// **'{count} 种颜色'**
  String colorCount(int count);

  /// 外部地图导航文案
  ///
  /// In zh, this message translates to:
  /// **'开始步行导航'**
  String get startWalkingNavigation;

  /// 外部地图导航文案
  ///
  /// In zh, this message translates to:
  /// **'选择导航应用'**
  String get chooseNavigationApp;

  /// 外部地图导航文案
  ///
  /// In zh, this message translates to:
  /// **'其他地图'**
  String get otherNavigationMaps;

  /// 外部地图导航文案
  ///
  /// In zh, this message translates to:
  /// **'无法打开地图，请稍后重试'**
  String get navigationLaunchFailed;

  /// 外部地图导航文案
  ///
  /// In zh, this message translates to:
  /// **'Apple 地图'**
  String get navigationAppleMaps;

  /// 外部地图导航文案
  ///
  /// In zh, this message translates to:
  /// **'Google 地图'**
  String get navigationGoogleMaps;

  /// 外部地图导航文案
  ///
  /// In zh, this message translates to:
  /// **'高德地图'**
  String get navigationAmap;

  /// 外部地图导航文案
  ///
  /// In zh, this message translates to:
  /// **'百度地图'**
  String get navigationBaiduMaps;

  /// 校园地图指南针按钮：把旋转后的地图校正为正北朝上
  ///
  /// In zh, this message translates to:
  /// **'正北朝上'**
  String get resetNorth;

  /// App accent color setting
  ///
  /// In zh, this message translates to:
  /// **'主题色'**
  String get appThemeColor;

  /// App accent color setting
  ///
  /// In zh, this message translates to:
  /// **'蓝色'**
  String get appThemeColorBlue;

  /// App accent color setting
  ///
  /// In zh, this message translates to:
  /// **'绿色'**
  String get appThemeColorGreen;

  /// App accent color setting
  ///
  /// In zh, this message translates to:
  /// **'橙色'**
  String get appThemeColorOrange;

  /// scoreCumulative
  ///
  /// In zh, this message translates to:
  /// **'累计'**
  String get scoreCumulative;

  /// scoreBySemester
  ///
  /// In zh, this message translates to:
  /// **'按学期'**
  String get scoreBySemester;

  /// scoreByYear
  ///
  /// In zh, this message translates to:
  /// **'按学年'**
  String get scoreByYear;

  /// scoreSemesterFormat
  ///
  /// In zh, this message translates to:
  /// **'学期显示方式'**
  String get scoreSemesterFormat;

  /// scoreFormatGrade
  ///
  /// In zh, this message translates to:
  /// **'年级 · 学期'**
  String get scoreFormatGrade;

  /// scoreFormatCalendar
  ///
  /// In zh, this message translates to:
  /// **'学年 · 学期'**
  String get scoreFormatCalendar;

  /// scoreAcademicYear
  ///
  /// In zh, this message translates to:
  /// **'学年'**
  String get scoreAcademicYear;

  /// Developer mode: developerMode
  ///
  /// In zh, this message translates to:
  /// **'开发者模式'**
  String get developerMode;

  /// Developer mode: developerModeSubtitle
  ///
  /// In zh, this message translates to:
  /// **'只读查看本机已有数据与诊断信息'**
  String get developerModeSubtitle;

  /// Developer mode: developerModeEnabled
  ///
  /// In zh, this message translates to:
  /// **'开发者模式已开启'**
  String get developerModeEnabled;

  /// Developer mode: developerModeDisabled
  ///
  /// In zh, this message translates to:
  /// **'开发者模式已关闭'**
  String get developerModeDisabled;

  /// Developer mode: developerModeEnableHint
  ///
  /// In zh, this message translates to:
  /// **'长按版本信息可开启开发者模式'**
  String get developerModeEnableHint;

  /// Developer mode: developerAvailableSources
  ///
  /// In zh, this message translates to:
  /// **'{available}/{total} 个来源可用'**
  String developerAvailableSources(int available, int total);

  /// Developer mode: developerFailedSources
  ///
  /// In zh, this message translates to:
  /// **'{count} 个来源异常'**
  String developerFailedSources(int count);

  /// Developer mode: developerLastCollected
  ///
  /// In zh, this message translates to:
  /// **'最近采集：{time}'**
  String developerLastCollected(String time);

  /// Developer mode: developerNeverCollected
  ///
  /// In zh, this message translates to:
  /// **'尚未采集'**
  String get developerNeverCollected;

  /// Developer mode: developerRefresh
  ///
  /// In zh, this message translates to:
  /// **'刷新'**
  String get developerRefresh;

  /// Developer mode: developerRefreshing
  ///
  /// In zh, this message translates to:
  /// **'正在只读采集本地数据…'**
  String get developerRefreshing;

  /// Developer mode: developerExport
  ///
  /// In zh, this message translates to:
  /// **'导出脱敏快照'**
  String get developerExport;

  /// Developer mode: developerExportSuccess
  ///
  /// In zh, this message translates to:
  /// **'已导出到 {path}'**
  String developerExportSuccess(String path);

  /// Developer mode: developerExportFailed
  ///
  /// In zh, this message translates to:
  /// **'导出失败：{message}'**
  String developerExportFailed(String message);

  /// Developer mode: developerCloseMode
  ///
  /// In zh, this message translates to:
  /// **'关闭开发者模式'**
  String get developerCloseMode;

  /// Developer mode: developerCloseConfirmTitle
  ///
  /// In zh, this message translates to:
  /// **'关闭开发者模式？'**
  String get developerCloseConfirmTitle;

  /// Developer mode: developerCloseConfirmMessage
  ///
  /// In zh, this message translates to:
  /// **'关闭后将清空当前快照、临时明文与受管理导出文件。'**
  String get developerCloseConfirmMessage;

  /// Developer mode: developerSearchHint
  ///
  /// In zh, this message translates to:
  /// **'搜索名称、键名或脱敏值'**
  String get developerSearchHint;

  /// Developer mode: developerNotCollectedHint
  ///
  /// In zh, this message translates to:
  /// **'未采集来源不参与搜索'**
  String get developerNotCollectedHint;

  /// Developer mode: developerSearchEmpty
  ///
  /// In zh, this message translates to:
  /// **'没有匹配的数据'**
  String get developerSearchEmpty;

  /// Developer mode: developerNoSnapshot
  ///
  /// In zh, this message translates to:
  /// **'尚未采集数据，点击刷新开始只读采集'**
  String get developerNoSnapshot;

  /// Developer mode: developerSectionOverview
  ///
  /// In zh, this message translates to:
  /// **'应用概览'**
  String get developerSectionOverview;

  /// Developer mode: developerSectionBusiness
  ///
  /// In zh, this message translates to:
  /// **'业务数据'**
  String get developerSectionBusiness;

  /// Developer mode: developerSectionRuntime
  ///
  /// In zh, this message translates to:
  /// **'运行状态'**
  String get developerSectionRuntime;

  /// Developer mode: developerSectionStorage
  ///
  /// In zh, this message translates to:
  /// **'本地存储'**
  String get developerSectionStorage;

  /// Developer mode: developerSectionSession
  ///
  /// In zh, this message translates to:
  /// **'会话与凭据'**
  String get developerSectionSession;

  /// Developer mode: developerSectionSystem
  ///
  /// In zh, this message translates to:
  /// **'系统与资源'**
  String get developerSectionSystem;

  /// Developer mode: developerSectionLogs
  ///
  /// In zh, this message translates to:
  /// **'日志'**
  String get developerSectionLogs;

  /// Developer mode: developerAllSections
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get developerAllSections;

  /// Developer mode: developerStatusSuccess
  ///
  /// In zh, this message translates to:
  /// **'读取成功'**
  String get developerStatusSuccess;

  /// Developer mode: developerStatusEmpty
  ///
  /// In zh, this message translates to:
  /// **'合法空值'**
  String get developerStatusEmpty;

  /// Developer mode: developerStatusNotLoaded
  ///
  /// In zh, this message translates to:
  /// **'未加载'**
  String get developerStatusNotLoaded;

  /// Developer mode: developerStatusNotFound
  ///
  /// In zh, this message translates to:
  /// **'不存在'**
  String get developerStatusNotFound;

  /// Developer mode: developerStatusFailed
  ///
  /// In zh, this message translates to:
  /// **'读取失败'**
  String get developerStatusFailed;

  /// Developer mode: developerStatusUnsupported
  ///
  /// In zh, this message translates to:
  /// **'平台不支持'**
  String get developerStatusUnsupported;

  /// Developer mode: developerEntryCount
  ///
  /// In zh, this message translates to:
  /// **'{count} 条'**
  String developerEntryCount(int count);

  /// Developer mode: developerTruncated
  ///
  /// In zh, this message translates to:
  /// **'已截断'**
  String get developerTruncated;

  /// Developer mode: developerTruncatedDetail
  ///
  /// In zh, this message translates to:
  /// **'原始大小 {size} 字节，原始数量 {count}'**
  String developerTruncatedDetail(String size, String count);

  /// Developer mode: developerDetail
  ///
  /// In zh, this message translates to:
  /// **'数据详情'**
  String get developerDetail;

  /// Developer mode: developerSourceDetail
  ///
  /// In zh, this message translates to:
  /// **'来源详情'**
  String get developerSourceDetail;

  /// Developer mode: developerTreeTab
  ///
  /// In zh, this message translates to:
  /// **'树形'**
  String get developerTreeTab;

  /// Developer mode: developerJsonTab
  ///
  /// In zh, this message translates to:
  /// **'JSON'**
  String get developerJsonTab;

  /// Developer mode: developerRawTab
  ///
  /// In zh, this message translates to:
  /// **'原始值'**
  String get developerRawTab;

  /// Developer mode: developerCopyField
  ///
  /// In zh, this message translates to:
  /// **'复制字段'**
  String get developerCopyField;

  /// Developer mode: developerCopyEntry
  ///
  /// In zh, this message translates to:
  /// **'复制条目'**
  String get developerCopyEntry;

  /// Developer mode: developerCopied
  ///
  /// In zh, this message translates to:
  /// **'已复制脱敏内容'**
  String get developerCopied;

  /// Developer mode: developerReveal
  ///
  /// In zh, this message translates to:
  /// **'临时查看'**
  String get developerReveal;

  /// Developer mode: developerHide
  ///
  /// In zh, this message translates to:
  /// **'隐藏'**
  String get developerHide;

  /// Developer mode: developerRevealCredential
  ///
  /// In zh, this message translates to:
  /// **'临时查看凭据'**
  String get developerRevealCredential;

  /// Developer mode: developerRevealCredentialConfirmTitle
  ///
  /// In zh, this message translates to:
  /// **'查看凭据？'**
  String get developerRevealCredentialConfirmTitle;

  /// Developer mode: developerRevealCredentialConfirmMessage
  ///
  /// In zh, this message translates to:
  /// **'凭据原文仅在当前页面临时显示，离开页面或进入后台将立即清除。'**
  String get developerRevealCredentialConfirmMessage;

  /// Developer mode: developerRevealUnavailable
  ///
  /// In zh, this message translates to:
  /// **'该字段无法查看原文'**
  String get developerRevealUnavailable;

  /// Developer mode: developerRevealFailed
  ///
  /// In zh, this message translates to:
  /// **'读取失败'**
  String get developerRevealFailed;

  /// Developer mode: developerCredentialMetadataOnly
  ///
  /// In zh, this message translates to:
  /// **'仅显示配置状态与来源，不包含凭据原文'**
  String get developerCredentialMetadataOnly;

  /// Developer mode: developerLocation
  ///
  /// In zh, this message translates to:
  /// **'位置'**
  String get developerLocation;

  /// Developer mode: developerReadApi
  ///
  /// In zh, this message translates to:
  /// **'读取接口'**
  String get developerReadApi;

  /// Developer mode: developerSensitivity
  ///
  /// In zh, this message translates to:
  /// **'敏感级别'**
  String get developerSensitivity;

  /// Developer mode: developerSideEffects
  ///
  /// In zh, this message translates to:
  /// **'只读说明'**
  String get developerSideEffects;

  /// Developer mode: developerPlatformNotes
  ///
  /// In zh, this message translates to:
  /// **'平台说明'**
  String get developerPlatformNotes;

  /// Developer mode: developerUpdatedAt
  ///
  /// In zh, this message translates to:
  /// **'更新时间'**
  String get developerUpdatedAt;

  /// Developer mode: developerSize
  ///
  /// In zh, this message translates to:
  /// **'大小'**
  String get developerSize;

  /// Developer mode: developerType
  ///
  /// In zh, this message translates to:
  /// **'类型'**
  String get developerType;

  /// Developer mode: developerKey
  ///
  /// In zh, this message translates to:
  /// **'键'**
  String get developerKey;

  /// Developer mode: developerStatus
  ///
  /// In zh, this message translates to:
  /// **'状态'**
  String get developerStatus;

  /// Developer mode: developerError
  ///
  /// In zh, this message translates to:
  /// **'错误'**
  String get developerError;

  /// Developer mode: developerNoEntries
  ///
  /// In zh, this message translates to:
  /// **'没有可展示的条目'**
  String get developerNoEntries;

  /// Developer mode: developerSelectEntry
  ///
  /// In zh, this message translates to:
  /// **'选择条目查看详情'**
  String get developerSelectEntry;

  /// Developer mode: developerEntriesTitle
  ///
  /// In zh, this message translates to:
  /// **'数据列表'**
  String get developerEntriesTitle;

  /// Developer mode: developerShowingCount
  ///
  /// In zh, this message translates to:
  /// **'显示 {shown}/{total}'**
  String developerShowingCount(int shown, int total);

  /// Developer mode: developerLoadMore
  ///
  /// In zh, this message translates to:
  /// **'加载更多'**
  String get developerLoadMore;

  /// Developer mode: developerSessionExpired
  ///
  /// In zh, this message translates to:
  /// **'身份上下文已变化，请刷新'**
  String get developerSessionExpired;

  /// Developer mode: developerRevealRevoked
  ///
  /// In zh, this message translates to:
  /// **'临时查看已撤销'**
  String get developerRevealRevoked;

  /// Developer mode: developerSensitivityPublic
  ///
  /// In zh, this message translates to:
  /// **'公开'**
  String get developerSensitivityPublic;

  /// Developer mode: developerSensitivityPersonal
  ///
  /// In zh, this message translates to:
  /// **'个人'**
  String get developerSensitivityPersonal;

  /// Developer mode: developerSensitivityCredential
  ///
  /// In zh, this message translates to:
  /// **'凭据'**
  String get developerSensitivityCredential;

  /// Developer mode: developerEmptyState
  ///
  /// In zh, this message translates to:
  /// **'暂无数据'**
  String get developerEmptyState;

  /// Developer mode: developerSourceAppInfo
  ///
  /// In zh, this message translates to:
  /// **'应用信息'**
  String get developerSourceAppInfo;

  /// Developer mode: developerSourceUserProfile
  ///
  /// In zh, this message translates to:
  /// **'用户资料'**
  String get developerSourceUserProfile;

  /// Developer mode: developerSourceCourses
  ///
  /// In zh, this message translates to:
  /// **'课程记录'**
  String get developerSourceCourses;

  /// Developer mode: developerSourceCoursesLegacy
  ///
  /// In zh, this message translates to:
  /// **'课程旧版缓存'**
  String get developerSourceCoursesLegacy;

  /// Developer mode: developerSourceIgnoreCourses
  ///
  /// In zh, this message translates to:
  /// **'忽略课程'**
  String get developerSourceIgnoreCourses;

  /// Developer mode: developerSourceCustomCourses
  ///
  /// In zh, this message translates to:
  /// **'自定义课程'**
  String get developerSourceCustomCourses;

  /// Developer mode: developerSourceGuestCourses
  ///
  /// In zh, this message translates to:
  /// **'游客课程'**
  String get developerSourceGuestCourses;

  /// Developer mode: developerSourceWarehouseImport
  ///
  /// In zh, this message translates to:
  /// **'课表导入数据'**
  String get developerSourceWarehouseImport;

  /// Developer mode: developerSourceSemester
  ///
  /// In zh, this message translates to:
  /// **'学期数据'**
  String get developerSourceSemester;

  /// Developer mode: developerSourceTimeInfo
  ///
  /// In zh, this message translates to:
  /// **'作息时间'**
  String get developerSourceTimeInfo;

  /// Developer mode: developerSourceScheduleTime
  ///
  /// In zh, this message translates to:
  /// **'作息缓存'**
  String get developerSourceScheduleTime;

  /// Developer mode: developerSourceScores
  ///
  /// In zh, this message translates to:
  /// **'成绩记录'**
  String get developerSourceScores;

  /// Developer mode: developerSourceScoresLegacy
  ///
  /// In zh, this message translates to:
  /// **'成绩旧版缓存'**
  String get developerSourceScoresLegacy;

  /// Developer mode: developerSourceExams
  ///
  /// In zh, this message translates to:
  /// **'考试安排'**
  String get developerSourceExams;

  /// Developer mode: developerSourceInfo
  ///
  /// In zh, this message translates to:
  /// **'通知信息'**
  String get developerSourceInfo;

  /// Developer mode: developerSourceProgram
  ///
  /// In zh, this message translates to:
  /// **'培养方案'**
  String get developerSourceProgram;

  /// Developer mode: developerSourceBus
  ///
  /// In zh, this message translates to:
  /// **'校车'**
  String get developerSourceBus;

  /// Developer mode: developerSourceElectricity
  ///
  /// In zh, this message translates to:
  /// **'电费数据'**
  String get developerSourceElectricity;

  /// Developer mode: developerSourceElectricityPrefs
  ///
  /// In zh, this message translates to:
  /// **'电费设置'**
  String get developerSourceElectricityPrefs;

  /// Developer mode: developerSourcePayment
  ///
  /// In zh, this message translates to:
  /// **'饭卡记录'**
  String get developerSourcePayment;

  /// Developer mode: developerSourceMap
  ///
  /// In zh, this message translates to:
  /// **'校园地图'**
  String get developerSourceMap;

  /// Developer mode: developerSourceStores
  ///
  /// In zh, this message translates to:
  /// **'Riverpod 状态'**
  String get developerSourceStores;

  /// Developer mode: developerSourceStaticCaches
  ///
  /// In zh, this message translates to:
  /// **'静态缓存摘要'**
  String get developerSourceStaticCaches;

  /// Developer mode: developerSourceWarehouseRepo
  ///
  /// In zh, this message translates to:
  /// **'适配仓库元数据'**
  String get developerSourceWarehouseRepo;

  /// Developer mode: developerSourcePrefs
  ///
  /// In zh, this message translates to:
  /// **'偏好设置'**
  String get developerSourcePrefs;

  /// Developer mode: developerSourceHiveBoxes
  ///
  /// In zh, this message translates to:
  /// **'Hive Box 元数据'**
  String get developerSourceHiveBoxes;

  /// Developer mode: developerSourceRequestCache
  ///
  /// In zh, this message translates to:
  /// **'请求缓存'**
  String get developerSourceRequestCache;

  /// Developer mode: developerSourceAuth
  ///
  /// In zh, this message translates to:
  /// **'会话上下文'**
  String get developerSourceAuth;

  /// Developer mode: developerSourceCredentials
  ///
  /// In zh, this message translates to:
  /// **'凭据状态'**
  String get developerSourceCredentials;

  /// Developer mode: developerSourceNotifications
  ///
  /// In zh, this message translates to:
  /// **'通知排期'**
  String get developerSourceNotifications;

  /// Developer mode: developerSourceWidget
  ///
  /// In zh, this message translates to:
  /// **'小组件快照'**
  String get developerSourceWidget;

  /// Developer mode: developerSourceSchoolConfig
  ///
  /// In zh, this message translates to:
  /// **'学校配置'**
  String get developerSourceSchoolConfig;

  /// Developer mode: developerSourceWarehouseFiles
  ///
  /// In zh, this message translates to:
  /// **'仓库文件'**
  String get developerSourceWarehouseFiles;

  /// Developer mode: developerSourceFiles
  ///
  /// In zh, this message translates to:
  /// **'应用文件'**
  String get developerSourceFiles;

  /// Developer mode: developerSourceErrorLog
  ///
  /// In zh, this message translates to:
  /// **'错误日志'**
  String get developerSourceErrorLog;

  /// Developer mode: developerCollectedAt
  ///
  /// In zh, this message translates to:
  /// **'采集时间'**
  String get developerCollectedAt;

  /// Developer mode: developerTapToExpand
  ///
  /// In zh, this message translates to:
  /// **'点击展开'**
  String get developerTapToExpand;

  /// 个人页校园服务入口与页面标题
  ///
  /// In zh, this message translates to:
  /// **'空教室查询'**
  String get emptyClassroomTitle;

  /// 空教室查询：校区筛选
  ///
  /// In zh, this message translates to:
  /// **'校区'**
  String get emptyClassroomCampus;

  /// 空教室查询：教学楼筛选
  ///
  /// In zh, this message translates to:
  /// **'教学楼'**
  String get emptyClassroomBuilding;

  /// 空教室查询：日期筛选
  ///
  /// In zh, this message translates to:
  /// **'日期'**
  String get emptyClassroomDate;

  /// 空教室查询：节次筛选
  ///
  /// In zh, this message translates to:
  /// **'节次'**
  String get emptyClassroomPeriod;

  /// 空教室查询：上午节次快捷选择
  ///
  /// In zh, this message translates to:
  /// **'上午'**
  String get emptyClassroomPeriodMorning;

  /// 空教室查询：中午节次快捷选择
  ///
  /// In zh, this message translates to:
  /// **'中午'**
  String get emptyClassroomPeriodNoon;

  /// 空教室查询：下午节次快捷选择
  ///
  /// In zh, this message translates to:
  /// **'下午'**
  String get emptyClassroomPeriodAfternoon;

  /// 空教室查询：晚上节次快捷选择
  ///
  /// In zh, this message translates to:
  /// **'晚上'**
  String get emptyClassroomPeriodEvening;

  /// 空教室查询：全天节次快捷选择
  ///
  /// In zh, this message translates to:
  /// **'全天'**
  String get emptyClassroomPeriodAll;

  /// 展开容量和类型筛选
  ///
  /// In zh, this message translates to:
  /// **'更多筛选'**
  String get emptyClassroomMoreFilters;

  /// 空教室查询：教室类型筛选
  ///
  /// In zh, this message translates to:
  /// **'教室类型'**
  String get emptyClassroomRoomType;

  /// 空教室查询：最低容量筛选
  ///
  /// In zh, this message translates to:
  /// **'最低容量'**
  String get emptyClassroomMinSeats;

  /// 空教室查询：教学楼、容量或类型不限
  ///
  /// In zh, this message translates to:
  /// **'不限'**
  String get emptyClassroomAny;

  /// 空教室查询：查询按钮
  ///
  /// In zh, this message translates to:
  /// **'查询'**
  String get emptyClassroomQuery;

  /// 空教室查询：查询中
  ///
  /// In zh, this message translates to:
  /// **'正在查询…'**
  String get emptyClassroomQuerying;

  /// 空教室查询：结果总数
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 间'**
  String emptyClassroomResultCount(int count);

  /// 空教室查询：按教学楼分组的小标题
  ///
  /// In zh, this message translates to:
  /// **'{building} {count} 间'**
  String emptyClassroomBuildingCount(String building, int count);

  /// 空教室查询：教室行副标题
  ///
  /// In zh, this message translates to:
  /// **'{floor} 层 {type} {seats} 座'**
  String emptyClassroomRoomSubtitle(int floor, String type, int seats);

  /// 空教室查询：无结果
  ///
  /// In zh, this message translates to:
  /// **'没有符合条件的教室'**
  String get emptyClassroomNoResult;

  /// 空教室查询：未选节次
  ///
  /// In zh, this message translates to:
  /// **'请至少选择一个节次'**
  String get emptyClassroomSelectPeriodFirst;

  /// 空教室查询：加载失败
  ///
  /// In zh, this message translates to:
  /// **'教室信息加载失败'**
  String get emptyClassroomLoadFailed;

  /// 空教室查询：登录失效
  ///
  /// In zh, this message translates to:
  /// **'教务系统登录已失效，请重新登录'**
  String get emptyClassroomSessionExpired;

  /// 空教室查询：去登录按钮
  ///
  /// In zh, this message translates to:
  /// **'去登录'**
  String get emptyClassroomGoLogin;

  /// 空教室查询：学校不支持
  ///
  /// In zh, this message translates to:
  /// **'当前学校暂不支持空教室查询'**
  String get emptyClassroomUnsupportedSchool;

  /// 空教室查询：容量输入不是有效数字
  ///
  /// In zh, this message translates to:
  /// **'请输入有效的座位数'**
  String get emptyClassroomInvalidMinSeats;

  /// User access key management accessKeysCalendar
  ///
  /// In zh, this message translates to:
  /// **'日历订阅'**
  String get accessKeysCalendar;

  /// User access key management accessKeysMcp
  ///
  /// In zh, this message translates to:
  /// **'光序 MCP'**
  String get accessKeysMcp;

  /// User access key management accessKeysCreate
  ///
  /// In zh, this message translates to:
  /// **'创建密钥'**
  String get accessKeysCreate;

  /// User access key management accessKeysName
  ///
  /// In zh, this message translates to:
  /// **'名称'**
  String get accessKeysName;

  /// User access key management accessKeysCourses
  ///
  /// In zh, this message translates to:
  /// **'课程'**
  String get accessKeysCourses;

  /// User access key management accessKeysExams
  ///
  /// In zh, this message translates to:
  /// **'考试安排'**
  String get accessKeysExams;

  /// User access key management accessKeysCalendarConsent
  ///
  /// In zh, this message translates to:
  /// **'生成只读链接，有效期 365 天。任何持有链接的人都能查看你的课程和考试。'**
  String get accessKeysCalendarConsent;

  /// User access key management accessKeysMcpConsent
  ///
  /// In zh, this message translates to:
  /// **'创建只读密钥，有效期 90 天。只向你信任的客户端提供配置。'**
  String get accessKeysMcpConsent;

  /// User access key management accessKeysGenerate
  ///
  /// In zh, this message translates to:
  /// **'确认生成'**
  String get accessKeysGenerate;

  /// User access key management accessKeysReady
  ///
  /// In zh, this message translates to:
  /// **'已生成'**
  String get accessKeysReady;

  /// User access key management accessKeysCopyLink
  ///
  /// In zh, this message translates to:
  /// **'复制订阅链接'**
  String get accessKeysCopyLink;

  /// User access key management accessKeysCopyConfig
  ///
  /// In zh, this message translates to:
  /// **'复制 MCP 配置'**
  String get accessKeysCopyConfig;

  /// User access key management accessKeysOpenCalendar
  ///
  /// In zh, this message translates to:
  /// **'添加到系统日历'**
  String get accessKeysOpenCalendar;

  /// 日历订阅链接右侧的导入按钮
  ///
  /// In zh, this message translates to:
  /// **'导入'**
  String get accessKeysImport;

  /// User access key management accessKeysDone
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get accessKeysDone;

  /// User access key management accessKeysRevoke
  ///
  /// In zh, this message translates to:
  /// **'撤销授权'**
  String get accessKeysRevoke;

  /// User access key management accessKeysRevokeHint
  ///
  /// In zh, this message translates to:
  /// **'撤销后，此密钥将停止提供数据。其他授权继续有效。'**
  String get accessKeysRevokeHint;

  /// User access key management accessKeysCalendarIntro
  ///
  /// In zh, this message translates to:
  /// **'订阅已同步的课程和考试。请先主动生成订阅链接。'**
  String get accessKeysCalendarIntro;

  /// User access key management accessKeysMcpIntro
  ///
  /// In zh, this message translates to:
  /// **'为每个 MCP 客户端创建独立密钥，并勾选它可以读取的数据。'**
  String get accessKeysMcpIntro;

  /// User access key management accessKeysError
  ///
  /// In zh, this message translates to:
  /// **'操作失败，请确认已登录西建大本科账号，并检查网络后重试。若创建超时，请先刷新列表。'**
  String get accessKeysError;

  /// User access key management accessKeysRetry
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get accessKeysRetry;

  /// User access key management accessKeysRevoked
  ///
  /// In zh, this message translates to:
  /// **'已撤销'**
  String get accessKeysRevoked;

  /// User access key management accessKeysActive
  ///
  /// In zh, this message translates to:
  /// **'有效'**
  String get accessKeysActive;

  /// User access key management accessKeysExpired
  ///
  /// In zh, this message translates to:
  /// **'过期'**
  String get accessKeysExpired;

  /// User access key management accessKeysExpires
  ///
  /// In zh, this message translates to:
  /// **'到期时间'**
  String get accessKeysExpires;

  /// User access key management accessKeysLastUsed
  ///
  /// In zh, this message translates to:
  /// **'最近使用'**
  String get accessKeysLastUsed;

  /// User access key management accessKeysNever
  ///
  /// In zh, this message translates to:
  /// **'尚未使用'**
  String get accessKeysNever;

  /// User access key management accessKeysGenerateLink
  ///
  /// In zh, this message translates to:
  /// **'生成订阅链接'**
  String get accessKeysGenerateLink;

  /// User access key management accessKeysSync
  ///
  /// In zh, this message translates to:
  /// **'更新共享数据'**
  String get accessKeysSync;

  /// User access key management accessKeysLogoutHint
  ///
  /// In zh, this message translates to:
  /// **'退出登录后，已配置的日历和 MCP 继续有效。重新登录同一账号可管理原有授权。'**
  String get accessKeysLogoutHint;

  /// Access key device copy
  ///
  /// In zh, this message translates to:
  /// **'在本机保留副本'**
  String get accessKeysSaveCopy;

  /// Access key device copy
  ///
  /// In zh, this message translates to:
  /// **'在本机额外保留副本，退出时可选择清理。登录同一账号也可从服务器查看。'**
  String get accessKeysSaveCopyHint;

  /// Access key device copy
  ///
  /// In zh, this message translates to:
  /// **'验证身份以使用保存的密钥'**
  String get accessKeysVerify;

  /// User key management lifecycle
  ///
  /// In zh, this message translates to:
  /// **'用户密钥'**
  String get accessKeysManage;

  /// User key management lifecycle
  ///
  /// In zh, this message translates to:
  /// **'统一管理日历订阅与 MCP 授权。'**
  String get accessKeysManageIntro;

  /// User key management lifecycle
  ///
  /// In zh, this message translates to:
  /// **'重试同一次创建'**
  String get accessKeysRetryCreation;

  /// User key management lifecycle
  ///
  /// In zh, this message translates to:
  /// **'该密钥已创建，但原文重试窗口已结束或授权已失效。请查看列表，原授权不会被重复创建。'**
  String get accessKeysReplayExpired;

  /// User key management lifecycle
  ///
  /// In zh, this message translates to:
  /// **'七天内到期，请及时更新外部配置'**
  String get accessKeysExpiringSoon;

  /// User key management lifecycle
  ///
  /// In zh, this message translates to:
  /// **'移除此账号在本机保存的密钥副本'**
  String get accessKeysRemoveCopies;

  /// User key management lifecycle
  ///
  /// In zh, this message translates to:
  /// **'副本清理失败，尚未退出。请重试，或取消勾选后退出。'**
  String get accessKeysCleanupFailed;

  /// User key management lifecycle
  ///
  /// In zh, this message translates to:
  /// **'用户密钥即将到期'**
  String get accessKeysExpiryTitle;

  /// User key management lifecycle
  ///
  /// In zh, this message translates to:
  /// **'有外部授权将在七天后到期，请打开光序查看并更新配置。'**
  String get accessKeysExpiryBody;

  /// Owner key reveal and copying
  ///
  /// In zh, this message translates to:
  /// **'用户密钥详情'**
  String get accessKeysDetails;

  /// Owner key reveal and copying
  ///
  /// In zh, this message translates to:
  /// **'查看或复制密钥'**
  String get accessKeysViewCopy;

  /// Owner key reveal and copying
  ///
  /// In zh, this message translates to:
  /// **'复制密钥'**
  String get accessKeysCopySecret;

  /// Owner key reveal and copying
  ///
  /// In zh, this message translates to:
  /// **'显示密钥'**
  String get accessKeysShowSecret;

  /// Owner key reveal and copying
  ///
  /// In zh, this message translates to:
  /// **'隐藏密钥'**
  String get accessKeysHideSecret;

  /// Owner key reveal and copying
  ///
  /// In zh, this message translates to:
  /// **'密钥已加密保存在服务器。登录同一账号后可随时查看或复制。'**
  String get accessKeysCloudAvailable;

  /// Owner key reveal and copying
  ///
  /// In zh, this message translates to:
  /// **'这把旧密钥只剩摘要，无法找回原文。可继续使用已经配置的客户端，或创建新密钥。'**
  String get accessKeysLegacyUnavailable;

  /// Owner key reveal and copying
  ///
  /// In zh, this message translates to:
  /// **'暂时无法解密密钥，请稍后重试或联系服务维护者检查加密密钥环。'**
  String get accessKeysDecryptionUnavailable;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'我的授权'**
  String get accessKeysPersonal;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'还没有授权'**
  String get accessKeysEmpty;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'正在加载…'**
  String get accessKeysLoading;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'列表尚未加载，请刷新'**
  String get accessKeysNotLoaded;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'刷新列表'**
  String get accessKeysRefresh;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'登录西建大本科教务账号后，可以创建和管理自己的密钥。'**
  String get accessKeysSignInHint;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'当前账号暂不支持个人密钥，目前只支持西安建筑科技大学本科教务账号。'**
  String get accessKeysUnsupported;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'不带密钥也能查询学校和 App 的公开信息。读取个人数据需要上方的密钥。'**
  String get accessKeysPublicHint;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'共享数据'**
  String get accessKeysSharedData;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'上次更新'**
  String get accessKeysLastSynced;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'尚未更新'**
  String get accessKeysNotSynced;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'数据有效至'**
  String get accessKeysDataExpires;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'部分已授权的数据还不可用，日历或 MCP 暂时读不到。请更新共享数据。'**
  String get accessKeysDataMissing;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'共享数据已更新'**
  String get accessKeysSyncDone;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'撤销失败，「{name}」仍然有效。'**
  String accessKeysRevokeFailed(String name);

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'学校登录已失效，自动登录没有成功。请重新登录后再试。'**
  String get accessKeysSessionExpired;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'学校系统暂时无法访问，请稍后再试。已共享的数据不受影响。'**
  String get accessKeysUpstreamUnavailable;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'共享数据已失效，创建没有完成。请重试，App 会先更新数据。'**
  String get accessKeysSyncRequired;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'这次创建与之前的请求冲突，已经取消。请查看列表后重新创建。'**
  String get accessKeysCreateConflict;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'服务器没有接受这次创建。请修改名称或权限后重新创建。'**
  String get accessKeysCreateRejected;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'上次创建还没有得到确认。重试会沿用同一次请求，不会重复创建。'**
  String get accessKeysPendingHint;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'放弃这次创建'**
  String get accessKeysDiscardCreation;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'名称最多 80 个字符，一个表情可能占多个字符'**
  String get accessKeysNameTooLong;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'用途（选填）'**
  String get accessKeysPurpose;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'例如「宿舍电脑的 Claude」。只方便自己辨认，不影响权限。'**
  String get accessKeysPurposeHint;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'用途最多 200 个字符'**
  String get accessKeysPurposeTooLong;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'可以读取的数据'**
  String get accessKeysPermissions;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'考试座位号'**
  String get accessKeysExamSeats;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'成绩、绩点和学分'**
  String get accessKeysScores;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'学业进度'**
  String get accessKeysProgress;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'培养方案课程'**
  String get accessKeysProgram;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'内容较敏感，只交给信任的软件'**
  String get accessKeysSensitive;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'修改密钥'**
  String get accessKeysEdit;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'保存修改'**
  String get accessKeysEditSave;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'密钥已更新'**
  String get accessKeysEdited;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'增加权限'**
  String get accessKeysAddPermissions;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'密钥已撤销或过期，不能再修改权限。'**
  String get accessKeysInactive;

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'将增加：{names}。所有已经拿到这把密钥的软件都能读取新增的数据。'**
  String accessKeysAddPermissionsHint(String names);

  /// User key management
  ///
  /// In zh, this message translates to:
  /// **'这些数据暂时没有更新成功：{names}。其他数据不受影响，可以稍后再试。'**
  String accessKeysSyncPartial(String names);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[
    'de',
    'en',
    'fr',
    'ja',
    'ko',
    'ru',
    'zh',
  ].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when language+script codes are specified.
  switch (locale.languageCode) {
    case 'zh':
      {
        switch (locale.scriptCode) {
          case 'Hant':
            return AppLocalizationsZhHant();
        }
        break;
      }
  }

  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
    case 'ja':
      return AppLocalizationsJa();
    case 'ko':
      return AppLocalizationsKo();
    case 'ru':
      return AppLocalizationsRu();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
