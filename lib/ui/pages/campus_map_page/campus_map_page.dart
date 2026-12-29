import 'dart:async';
import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoIcons, CupertinoSearchTextField;
import 'package:material_ui/material_ui.dart';
import 'package:luamris_ui/luamris_ui.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ios_club_app/state/user_store.dart';
import 'package:latlong2/latlong.dart';
import 'package:ios_club_app/state/map_notifier.dart';
import 'package:ios_club_app/state/map_state.dart';
import 'package:ios_club_app/features/basic/models/school.dart';
import 'package:ios_club_app/core/extensions/localization_extensions.dart';
import 'package:ios_club_app/routes/router.dart';
import 'package:ios_club_app/state/school_store.dart';
import '../../../core/services/external_navigation_service.dart';
import '../../../core/utils/platform_utils.dart';
import 'map_compass_button.dart';
import 'navigation_app_picker.dart';

class CampusMapPage extends ConsumerStatefulWidget {
  const CampusMapPage({super.key});

  @override
  ConsumerState<CampusMapPage> createState() => _CampusMapPageState();
}

class _CampusMapPageState extends ConsumerState<CampusMapPage>
    with SingleTickerProviderStateMixin {
  static const double _minMapZoom = 4.0;
  static const double _maxMapZoom = 19.0;
  static const int _maxNativeTileZoom = 18;

  /// 与 MainApp 保持一致：窗口宽度超过该值时按平板布局处理，
  /// 此时没有底部导航栏兜底，地图需要自己提供返回键。
  static const double _tabletMinWindowWidth = 600.0;

  static const Duration _northResetMinDuration = Duration(milliseconds: 220);
  static const Duration _northResetMaxDuration = Duration(milliseconds: 480);

  late final MapController _mapController;
  late final TextEditingController _searchController;
  late final AnimationController _northResetAnimation;
  Timer? _locationRefreshTimer;
  final ValueNotifier<double> _mapRotation = ValueNotifier<double>(0);
  double _northResetFrom = 0;
  double _northResetDelta = 0;
  CampusPOI? _selectedPOI;
  bool _isSidebarOpen = true;
  bool _isOpeningNavigation = false;
  final ExternalNavigationService _navigation = ExternalNavigationService();

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _searchController = TextEditingController();
    _northResetAnimation = AnimationController(
      vsync: this,
      duration: _northResetMinDuration,
    )..addListener(_onNorthResetAnimationTick);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(mapNotifierProvider.notifier).checkLocationPermission().then((
        _,
      ) {
        if (!mounted) return;
        final location = ref.read(mapNotifierProvider).currentLocation;
        if (location != null) _moveToLocation(location);
      });
      ref.read(mapNotifierProvider.notifier).fetchCampusPOIs();
      _locationRefreshTimer = Timer.periodic(
        const Duration(milliseconds: 1500),
        (_) => ref.read(mapNotifierProvider.notifier).refreshLocation(),
      );
    });
  }

  @override
  void dispose() {
    _locationRefreshTimer?.cancel();
    _northResetAnimation.dispose();
    _mapRotation.dispose();
    _mapController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _moveToLocation(LatLng loc, {double zoom = 17.5}) {
    _mapController.move(loc, zoom.clamp(_minMapZoom, _maxMapZoom));
    McHaptics.light();
  }

  void _zoomBy(double delta) {
    final nextZoom = (_mapController.camera.zoom + delta).clamp(
      _minMapZoom,
      _maxMapZoom,
    );
    _mapController.move(_mapController.camera.center, nextZoom);
    McHaptics.light();
  }

  /// Keeps the on-screen compass in sync with the camera rotation.
  ///
  /// User gestures cancel an in-flight "reset to north" animation so that the
  /// map never fights the user's fingers.
  void _onMapEvent(MapEvent event) {
    final rotation = normalizeMapRotation(event.camera.rotation);
    final changed = (rotation - _mapRotation.value).abs() > 0.001;
    if (_northResetAnimation.isAnimating &&
        changed &&
        event.source != MapEventSource.mapController) {
      _northResetAnimation.stop();
    }
    if (!changed) return;
    _mapRotation.value = rotation;
  }

  void _onNorthResetAnimationTick() {
    final eased = Curves.easeOutCubic.transform(_northResetAnimation.value);
    _mapController.rotate(_northResetFrom + _northResetDelta * eased);
  }

  /// Rotates the map back so that north is up, along the shortest path.
  void _resetNorth() {
    McHaptics.light();
    final from = _mapRotation.value;
    final delta = shortestRotationToNorth(from);
    if (delta.abs() < 0.5) return;
    _northResetFrom = from;
    _northResetDelta = delta;
    final milliseconds = (220 + delta.abs() * 1.6).round().clamp(
      _northResetMinDuration.inMilliseconds,
      _northResetMaxDuration.inMilliseconds,
    );
    _northResetAnimation.duration = Duration(milliseconds: milliseconds);
    _northResetAnimation.forward(from: 0);
  }

  Future<void> _onPOITap(CampusPOI poi, {required bool showDetails}) async {
    setState(() => _selectedPOI = poi);
    _moveToLocation(poi.position);
    if (!showDetails) return;

    await showMcBottomSheet<void>(
      context: context,
      detents: const [0.35, 0.6],
      scrollable: true,
      contentPadding: const EdgeInsets.fromLTRB(
        McSpacing.lg,
        McSpacing.sm,
        McSpacing.lg,
        McSpacing.xl,
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) {
          Future<void> navigate({bool chooseApp = false}) async {
            final action = _openNavigation(
              destination: poi,
              chooseApp: chooseApp,
            );
            refresh(() {});
            await action;
            if (context.mounted) refresh(() {});
          }

          return _buildPOIDetails(context, poi, navigate);
        },
      ),
    );
    if (mounted) setState(() => _selectedPOI = null);
  }

  Widget _buildTileLayer() => TileLayer(
    urlTemplate:
        'https://webrd0{s}.is.autonavi.com/appmaptile?lang=zh_cn&size=1&scale=1&style=8&x={x}&y={y}&z={z}',
    subdomains: const ['1', '2', '3', '4'],
    maxZoom: _maxMapZoom,
    maxNativeZoom: _maxNativeTileZoom,
  );

  void _toggleSidebar() {
    setState(() {
      _isSidebarOpen = !_isSidebarOpen;
    });
    McHaptics.medium();
  }

  /// 返回地图入口页。
  ///
  /// 地图通常由个人中心以 push 方式打开，直接 pop 即可；若是深链直达、
  /// 没有可回退的页面，则退回地图入口所在的分支，避免用户被困在页面里。
  void _handleBack() {
    McHaptics.light();
    if (AppRouter.router.canPop()) {
      AppRouter.pop();
      return;
    }
    AppRouter.go(AppRoutes.profile);
  }

  @override
  Widget build(BuildContext context) {
    final mapState = ref.watch(mapNotifierProvider);
    final colors = context.mc.colors;
    final padding = MediaQuery.of(context).padding;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final isLogin = ref.watch(userStoreProvider).isLogin;
    final school = ref.watch(schoolStoreProvider).school;
    final canMap = school?.supports(Feature.map) ?? true;

    if (school != null && !canMap) {
      return McPageScaffold(
        navigationBarStyle: McNavigationBarStyle.compact,
        title: context.l10n.campusMap,
        slivers: [
          McSliverCenter(
            child: McEmpty.placeholder(
              card: false,
              icon: CupertinoIcons.info_circle,
              title: context.l10n.schoolNotSupported,
            ),
          ),
        ],
      );
    }

    if (!isLogin) {
      return McPageScaffold(
        navigationBarStyle: McNavigationBarStyle.compact,
        title: context.l10n.campusMap,
        slivers: [
          McSliverCenter(
            child: McEmpty.placeholder(
              card: false,
              title: context.l10n.guestMode,
              description: context.l10n.guestModeSubtitle,
              icon: CupertinoIcons.lock,
            ),
          ),
        ],
      );
    }

    final filteredPOIs = mapState.searchQuery.isEmpty
        ? mapState.campusPOIs
        : mapState.campusPOIs
              .where(
                (poi) =>
                    poi.name.toLowerCase().contains(
                      mapState.searchQuery.toLowerCase(),
                    ) ||
                    poi.description.toLowerCase().contains(
                      mapState.searchQuery.toLowerCase(),
                    ),
              )
              .toList();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDarkMode
            ? Brightness.light
            : Brightness.dark,
        statusBarBrightness: isDarkMode ? Brightness.dark : Brightness.light,
        systemStatusBarContrastEnforced: false,
      ),
      child: McPageScaffold.builder(
        bodyBuilder: (context, mediaPadding) => LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 700;
            final reduceMotion = McMotion.reduceMotionOf(context);
            // 平板窗口没有底部导航栏兜底，无论侧边栏展开还是收起都要有返回键。
            final showBackButton =
                isWide ||
                MediaQuery.sizeOf(context).width > _tabletMinWindowWidth;

            return Stack(
              children: [
                // 1. Map Layer (Now always full screen)
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: mapState.campusPOIs.isNotEmpty
                        ? mapState.campusPOIs.first.position
                        : const LatLng(34.2312, 108.9632),
                    initialZoom: 16.0,
                    maxZoom: _maxMapZoom,
                    onMapEvent: _onMapEvent,
                    onTap: (_, _) {
                      setState(() => _selectedPOI = null);
                    },
                  ),
                  children: [
                    // 滤镜套在整个图层上，不再每个瓦片各合成两次。
                    if (isDarkMode)
                      ColorFiltered(
                        colorFilter: const ColorFilter.matrix(<double>[
                          -1, 0, 0, 0, 255, // R
                          0, -1, 0, 0, 255, // G
                          0, 0, -1, 0, 255, // B
                          0, 0, 0, 1, 0, // A
                        ]),
                        child: ColorFiltered(
                          colorFilter: ColorFilter.mode(
                            colors.primary.withValues(alpha: 0.05),
                            BlendMode.colorBurn,
                          ),
                          child: _buildTileLayer(),
                        ),
                      )
                    else
                      _buildTileLayer(),
                    MarkerLayer(
                      markers: [
                        ...filteredPOIs.map(
                          (poi) => Marker(
                            point: poi.position,
                            width: 120,
                            height: 60,
                            child: GestureDetector(
                              onTap: () => _onPOITap(poi, showDetails: !isWide),
                              child: _buildPOIMarker(
                                poi,
                                colors,
                                _selectedPOI == poi,
                              ),
                            ),
                          ),
                        ),
                        if (mapState.currentLocation != null)
                          Marker(
                            point: mapState.currentLocation!,
                            width: 60,
                            height: 60,
                            child: _buildMyLocationMarker(colors),
                          ),
                      ],
                    ),
                  ],
                ),

                // 2. Search & Categories Panel (Top - Mobile Only)
                if (!isWide)
                  Positioned(
                    top: padding.top + 12,
                    left: 16,
                    right: 16,
                    child: _buildFloatingTopPanel(
                      colors,
                      filteredPOIs,
                      showBackButton: showBackButton,
                    ),
                  ),

                // Keep the sidebar's layout fixed and translate it offscreen.
                if (isWide) ...[
                  Positioned(
                    top: padding.top + 76,
                    left: 0,
                    bottom: 20,
                    width: 340,
                    child: AnimatedSlide(
                      offset: _isSidebarOpen
                          ? Offset.zero
                          : const Offset(-1, 0),
                      duration: reduceMotion
                          ? Duration.zero
                          : McMotion.standard,
                      curve: McMotion.defaultCurve,
                      child: Padding(
                        padding: const EdgeInsets.only(left: McSpacing.lg),
                        child: ExcludeFocus(
                          excluding: !_isSidebarOpen,
                          child: ExcludeSemantics(
                            excluding: !_isSidebarOpen,
                            child: IgnorePointer(
                              ignoring: !_isSidebarOpen,
                              child: _buildSidebar(
                                mapState,
                                colors,
                                filteredPOIs,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: padding.top + 20,
                    left: 20,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildBackButton(colors),
                        const SizedBox(width: McSpacing.xs),
                        _buildSidebarToggle(colors),
                      ],
                    ),
                  ),
                ],

                // 5. Map Controls (Right)
                Positioned(
                  bottom: isWide ? 40 : 120,
                  right: 16,
                  child: _buildMapControls(mapState, colors),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildBackButton(McColors colors) {
    return _buildFloatingIconButton(
      colors: colors,
      icon: CupertinoIcons.arrow_left,
      tooltip: context.l10n.back,
      onPressed: _handleBack,
    );
  }

  Widget _buildSidebarToggle(McColors colors) {
    return _buildFloatingIconButton(
      colors: colors,
      icon: _isSidebarOpen
          ? CupertinoIcons.chevron_left
          : CupertinoIcons.sidebar_left,
      tooltip: _isSidebarOpen
          ? context.l10n.collapseSidebar
          : context.l10n.expandSidebar,
      onPressed: _toggleSidebar,
    );
  }

  /// 地图上统一风格的悬浮圆形按钮（半透明毛玻璃）。
  Widget _buildFloatingIconButton({
    required McColors colors,
    required IconData icon,
    required VoidCallback onPressed,
    String? tooltip,
  }) {
    return McJellyPress(
      child: MapGlassPanel(
        radius: 24,
        child: IconButton(
          icon: Icon(icon, color: colors.label),
          tooltip: tooltip,
          onPressed: onPressed,
        ),
      ),
    );
  }

  Widget _buildPOIMarker(CampusPOI poi, McColors colors, bool isSelected) {
    final radius = BorderRadius.circular(20);
    return AnimatedScale(
      scale: isSelected ? 1.2 : 1.0,
      duration: const Duration(milliseconds: 200),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: ShapeDecoration(
              color: isSelected ? colors.primary : colors.cardBackground,
              shape: McSmoothCorners.shape(
                radius,
                side: BorderSide(
                  color: isSelected
                      ? colors.onAccent
                      : colors.separator.withValues(alpha: 0.2),
                  width: 1.5,
                ),
              ),
              shadows: [
                BoxShadow(
                  color: colors.shadowColor.withValues(alpha: 0.1),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Text(
              poi.name,
              style: McTextStyles.label(context).copyWith(
                fontWeight: FontWeight.bold,
                color: isSelected ? colors.onAccent : colors.label,
              ),
            ),
          ),
          const SizedBox(height: McSpacing.xxs),
          Icon(
            CupertinoIcons.placemark_fill,
            color: isSelected
                ? colors.primary
                : colors.primary.withValues(alpha: 0.7),
            size: 24,
          ),
        ],
      ),
    );
  }

  Widget _buildMyLocationMarker(McColors colors) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.2),
            shape: BoxShape.circle,
          ),
        ),
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: colors.onAccent,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: colors.primary,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _onSearchChanged(String value) =>
      ref.read(mapNotifierProvider.notifier).updateSearchQuery(value);

  Widget _buildFloatingTopPanel(
    McColors colors,
    List<CampusPOI> filteredPOIs, {
    required bool showBackButton,
  }) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MapGlassPanel(
          radius: 24,
          blurSigma: 12,
          density: McGlassDensity.thick,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: EdgeInsets.only(
              left: showBackButton ? 6 : McSpacing.md,
              right: McSpacing.sm,
            ),
            child: Row(
              children: [
                if (showBackButton) ...[
                  IconButton(
                    tooltip: l10n.back,
                    onPressed: _handleBack,
                    icon: Icon(
                      CupertinoIcons.arrow_left,
                      color: colors.label,
                      size: 22,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  Container(
                    width: 1,
                    height: 20,
                    margin: const EdgeInsets.symmetric(
                      horizontal: McSpacing.xs,
                    ),
                    color: colors.separator.withValues(alpha: 0.2),
                  ),
                ],
                Expanded(
                  child: CupertinoSearchTextField(
                    controller: _searchController,
                    placeholder: l10n.searchLocation,
                    onChanged: _onSearchChanged,
                    backgroundColor: Colors.transparent,
                    prefixInsets: EdgeInsetsDirectional.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: McSpacing.xs,
                      vertical: McSpacing.sm,
                    ),
                    style: TextStyle(color: colors.label, fontSize: 16),
                    placeholderStyle: TextStyle(
                      color: colors.secondaryLabel,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (filteredPOIs.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: filteredPOIs.map((poi) {
                final isSelected = _selectedPOI == poi;
                return Padding(
                  padding: const EdgeInsets.only(right: McSpacing.xs),
                  child: FilterChip(
                    label: Text(poi.name),
                    selected: isSelected,
                    onSelected: (_) => _onPOITap(poi, showDetails: true),
                    backgroundColor: colors.cardOverlay,
                    selectedColor: colors.primarySoft,
                    labelStyle: McTextStyles.footnote(context).copyWith(
                      color: isSelected ? colors.primary : colors.label,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.w500,
                    ),
                    shape: const StadiumBorder(),
                    side: BorderSide(
                      color: isSelected
                          ? colors.primary
                          : colors.separator.withValues(alpha: 0.2),
                      width: 0.5,
                    ),
                    showCheckmark: false,
                    elevation: 0,
                    pressElevation: 0,
                  ),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildMapControls(MapState mapState, McColors colors) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Compass / reset-north control
        ValueListenableBuilder<double>(
          valueListenable: _mapRotation,
          builder: (context, rotation, _) => MapCompassButton(
            rotation: rotation,
            tooltip: context.l10n.resetNorth,
            onResetNorth: _resetNorth,
          ),
        ),
        const SizedBox(height: McSpacing.sm),
        // Zoom Controls
        MapGlassPanel(
          radius: 22,
          child: SizedBox(
            width: 44,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildControlItem(
                  icon: CupertinoIcons.add,
                  onTap: () => _zoomBy(1),
                  colors: colors,
                ),
                Divider(
                  height: 1,
                  color: colors.separator.withValues(alpha: 0.1),
                ),
                _buildControlItem(
                  icon: CupertinoIcons.minus,
                  onTap: () => _zoomBy(-1),
                  colors: colors,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: McSpacing.sm),
        // Location Control
        MapGlassPanel(
          radius: 22,
          child: _buildControlItem(
            icon: mapState.isLoadingLocation
                ? CupertinoIcons.hourglass
                : CupertinoIcons.scope,
            onTap: () {
              if (mapState.currentLocation != null) {
                _moveToLocation(mapState.currentLocation!);
              } else {
                ref
                    .read(mapNotifierProvider.notifier)
                    .checkLocationPermission(openSettingsOnFailure: true);
              }
            },
            colors: colors,
            iconColor: mapState.currentLocation != null
                ? colors.primary
                : colors.label,
          ),
        ),
      ],
    );
  }

  Widget _buildControlItem({
    required IconData icon,
    required VoidCallback onTap,
    required McColors colors,
    Color? iconColor,
  }) {
    return McAnimatedButton(
      onTap: onTap,
      scaleOnPress: 0.92,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Icon(icon, color: iconColor ?? colors.secondaryLabel, size: 22),
      ),
    );
  }

  Widget _buildSidebar(
    MapState mapState,
    McColors colors,
    List<CampusPOI> filteredPOIs,
  ) {
    final l10n = context.l10n;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return McGlass(
      radius: McGlassTheme.cardRadiusOf(context),
      blurSigma: 20,
      density: McGlassDensity.sheet,
      color: isDarkMode
          ? colors.cardBackground.withValues(alpha: 0.8)
          : colors.cardOverlay.withValues(alpha: 0.7),
      side: BorderSide(
        color: colors.separator.withValues(alpha: 0.15),
        width: 0.8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              McSpacing.xl,
              McSpacing.xxl,
              McSpacing.xl,
              McSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                McSearchField(
                  controller: _searchController,
                  placeholder: l10n.search,
                  onChanged: _onSearchChanged,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: McSpacing.lg),
            child: Divider(
              height: 1,
              color: colors.separator.withValues(alpha: 0.2),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: McSpacing.md),
              itemCount: filteredPOIs.length,
              separatorBuilder: (_, _) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: McSpacing.xl),
                child: Divider(
                  height: 1,
                  color: colors.separator.withValues(alpha: 0.1),
                ),
              ),
              itemBuilder: (context, index) {
                final poi = filteredPOIs[index];
                final isSelected = _selectedPOI == poi;
                return McListTile(
                  borderRadius: BorderRadius.zero,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: McSpacing.xl,
                    vertical: McSpacing.xs,
                  ),
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? colors.primary
                          : colors.primarySoft.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      CupertinoIcons.placemark_fill,
                      color: isSelected ? colors.onAccent : colors.primary,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    poi.name,
                    style: McTextStyles.navTitle(context).copyWith(
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w600,
                      color: isSelected ? colors.primary : colors.label,
                    ),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      poi.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: McTextStyles.footnote(
                        context,
                      ).copyWith(color: colors.secondaryLabel),
                    ),
                  ),
                  trailing: isSelected
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: l10n.startWalkingNavigation,
                              onPressed: _isOpeningNavigation
                                  ? null
                                  : () => _openNavigation(destination: poi),
                              icon: const Icon(CupertinoIcons.location),
                            ),
                            IconButton(
                              tooltip: l10n.otherNavigationMaps,
                              onPressed: _isOpeningNavigation
                                  ? null
                                  : () => _openNavigation(
                                      destination: poi,
                                      chooseApp: true,
                                    ),
                              icon: const Icon(CupertinoIcons.ellipsis),
                            ),
                          ],
                        )
                      : null,
                  onTap: () => _onPOITap(poi, showDetails: false),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openNavigation({
    bool chooseApp = false,
    CampusPOI? destination,
  }) async {
    final CampusPOI? poi = destination ?? _selectedPOI;
    if (poi == null || _isOpeningNavigation) return;
    setState(() => _isOpeningNavigation = true);
    try {
      final List<ExternalMap> maps = await _navigation.availableMaps();
      ExternalMap? selected = await _navigation.preferredMap();
      if (!maps.contains(selected)) selected = null;
      if (!mounted) return;
      if (maps.isEmpty) {
        selected = PlatformUtils.isIOS ? ExternalMap.apple : ExternalMap.baidu;
      } else if (chooseApp ||
          (selected == null &&
              maps.length > 1 &&
              !(PlatformUtils.isIOS && maps.contains(ExternalMap.apple)))) {
        selected = await showMcBottomSheet<ExternalMap>(
          context: context,
          builder: (_) => NavigationAppPicker(maps: maps),
          showHandle: true,
          contentPadding: const EdgeInsets.fromLTRB(
            McSpacing.xs,
            McSpacing.xxs,
            McSpacing.xs,
            McSpacing.sm,
          ),
          maxHeight: MediaQuery.sizeOf(context).height * 0.6,
          scrollable: true,
        );
        if (selected == null) return;
      } else {
        selected ??= maps.first;
      }
      if (!mounted) return;
      final bool opened = await _navigation.open(
        map: selected,
        latitude: poi.position.latitude,
        longitude: poi.position.longitude,
        name: poi.name,
        webOnly: maps.isEmpty,
      );
      if (!opened && mounted) {
        McFeedback.showError(
          context,
          message: context.l10n.navigationLaunchFailed,
        );
      }
    } catch (error) {
      debugPrint('CampusMapPage: navigation failed for ${poi.name}: $error');
      if (mounted) {
        McFeedback.showError(
          context,
          message: context.l10n.navigationLaunchFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _isOpeningNavigation = false);
    }
  }

  Widget _buildPOIDetails(
    BuildContext context,
    CampusPOI poi,
    Future<void> Function({bool chooseApp}) navigate,
  ) {
    final l10n = context.l10n;
    final colors = context.mc.colors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                poi.name,
                style: McTextStyles.title(
                  context,
                ).copyWith(fontWeight: FontWeight.bold, color: colors.label),
              ),
            ),
            IconButton.filled(
              onPressed: _isOpeningNavigation
                  ? null
                  : () => navigate(chooseApp: true),
              tooltip: l10n.otherNavigationMaps,
              icon: const Icon(CupertinoIcons.ellipsis),
              style: IconButton.styleFrom(
                backgroundColor: colors.onAccent,
                foregroundColor: colors.primary,
              ),
            ),
            IconButton.filled(
              onPressed: _isOpeningNavigation ? null : () => navigate(),
              tooltip: l10n.startWalkingNavigation,
              icon: const Icon(CupertinoIcons.location_fill),
              style: IconButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: colors.onAccent,
              ),
            ),
          ],
        ),
        const SizedBox(height: McSpacing.xl),
        if (poi.description.isNotEmpty) ...[
          _buildInfoSection(
            title: l10n.buildingIntro,
            content: poi.description,
            icon: CupertinoIcons.info_circle,
            colors: colors,
          ),
          const SizedBox(height: McSpacing.md),
        ],
        _buildInfoSection(
          title: l10n.specificLocation,
          content:
              '${poi.position.latitude.toStringAsFixed(6)}, ${poi.position.longitude.toStringAsFixed(6)}',
          icon: CupertinoIcons.map,
          colors: colors,
        ),
      ],
    );
  }

  Widget _buildInfoSection({
    required String title,
    required String content,
    required IconData icon,
    required McColors colors,
  }) {
    return Container(
      padding: const EdgeInsets.all(McSpacing.md),
      decoration: ShapeDecoration(
        color: colors.surfaceRaised,
        shape: McSmoothCorners.shape(BorderRadius.circular(McRadii.lg)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: colors.secondaryLabel),
              const SizedBox(width: McSpacing.xs),
              Text(
                title,
                style: McTextStyles.muted(context).copyWith(
                  fontWeight: FontWeight.bold,
                  color: colors.secondaryLabel,
                ),
              ),
            ],
          ),
          const SizedBox(height: McSpacing.xs),
          Text(
            content,
            style: McTextStyles.subhead(
              context,
            ).copyWith(height: 1.5, color: colors.label),
          ),
        ],
      ),
    );
  }
}
