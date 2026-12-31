// Redesigned Home Screen (landing marketplace experience for EURO / اليورو).
//
// Top-to-bottom sections:
// 1. Hero Search Card (3 tabs: اسم/رقم القطعة, رقم الشاسيه, الموديل + camera scan + solid blue بحث button)
// 2. Brand Intro Banner (كرت التعريف + تصفح الكتالوج CTA)
// 3. Top 6 Car Brands 3x2 Grid (الماركات المتوفرة: Mercedes-Benz, BMW, Audi, Range Rover, Volkswagen, Jaguar)
// 4. Catalog Preview (مختارات الكتالوج: 4 compact cards + عرض المزيد)
// 5. Top Workshops Leaderboard (الورشات الأكثر سحباً with #1 Gold / #2 Silver / #3 Bronze badges)
// 6. Bottom Support & Special Request Cards (ما لقيت القطعة؟ + دليل المستخدم)

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../core/session_store.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../widgets/feedback.dart';
import '../../widgets/inputs.dart';
import '../../widgets/panel.dart';
import '../../widgets/part_image.dart';
import '../../widgets/tx.dart';
import '../../widgets/verified_badges.dart';
import '../account/support_screen.dart';
import '../catalog/catalog_screen.dart';
import '../catalog/part_card.dart';
import '../catalog/part_details_screen.dart';
import '../catalog/vin_scanner_screen.dart';
import '../special/special_request_screen.dart';
import '../workshops/workshops_screen.dart';

enum HeroSearchTab { part, vin, model }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  static const String welcomeGlassBannerSeenKey = 'has_seen_welcome_glass_banner';

  @visibleForTesting
  static void resetColdLaunchEntranceForTest() {
    _HomeScreenState._hasPlayedColdLaunchEntrance = false;
  }

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  static bool _hasPlayedColdLaunchEntrance = false;

  final TextEditingController _search = TextEditingController();
  HeroSearchTab _searchTab = HeroSearchTab.part;
  String _selectedBrand = '';
  String _selectedModel = '';
  String _selectedYear = '';

  late final AnimationController _entranceController;
  late final Animation<double> _searchEntrance;
  late final Animation<double> _carouselEntrance;
  late final Animation<double> _brandsEntrance;

  late final AnimationController _bannerController;
  late final CurvedAnimation _bannerCurved;
  Timer? _bannerTimer;
  bool _bannerChecked = false;
  bool _showWelcomeBanner = false;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _searchEntrance = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.0, 0.50, curve: Curves.easeOutCubic),
    );
    _carouselEntrance = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.22, 0.74, curve: Curves.easeOutCubic),
    );
    _brandsEntrance = CurvedAnimation(
      parent: _entranceController,
      curve: const Interval(0.44, 1.0, curve: Curves.easeOutCubic),
    );
    _bannerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _bannerCurved = CurvedAnimation(
      parent: _bannerController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    if (!_hasPlayedColdLaunchEntrance) {
      _hasPlayedColdLaunchEntrance = true;
      unawaited(_entranceController.forward());
    } else {
      _entranceController.value = 1.0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_bannerChecked) {
      _bannerChecked = true;
      unawaited(_maybeShowWelcomeBanner());
    }
  }

  Future<void> _maybeShowWelcomeBanner() async {
    final SessionStore store = AppScope.read(context).store;
    String? seen;
    try {
      seen = await store.read(HomeScreen.welcomeGlassBannerSeenKey);
    } catch (_) {
      seen = null;
    }
    if (!mounted || seen == '1') {
      return;
    }
    try {
      await store.write(HomeScreen.welcomeGlassBannerSeenKey, '1');
    } catch (_) {
      // Non-fatal: still display the welcome banner for this visit.
    }
    if (!mounted) {
      return;
    }
    setState(() => _showWelcomeBanner = true);
    unawaited(_bannerController.forward());
    _bannerTimer?.cancel();
    _bannerTimer = Timer(const Duration(milliseconds: 3200), _dismissWelcomeBanner);
  }

  void _dismissWelcomeBanner() {
    _bannerTimer?.cancel();
    _bannerTimer = null;
    if (!mounted || !_showWelcomeBanner) {
      return;
    }
    unawaited(
      _bannerController.reverse().whenComplete(() {
        if (mounted) {
          setState(() => _showWelcomeBanner = false);
        }
      }),
    );
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _bannerTimer = null;
    _bannerCurved.dispose();
    _bannerController.dispose();
    _entranceController.dispose();
    _search.dispose();
    super.dispose();
  }

  String get _searchHint => switch (_searchTab) {
    HeroSearchTab.part => 'اسم القطعة أو رقم القطعة',
    HeroSearchTab.vin => 'أدخل رقم الشاصيه (VIN) المكون من 17 خانة',
    HeroSearchTab.model => 'اختر بيانات المركبة للبحث',
  };

  void _runSearch([String? overrideQuery]) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_searchTab == HeroSearchTab.model && overrideQuery == null) {
      _runVehicleSearch();
      return;
    }
    final String query = (overrideQuery ?? _search.text).trim();
    openCatalogScreen(context, query: query);
  }

  void _runVehicleSearch() {
    final String brand = _selectedBrand.trim();
    final String model = _selectedModel.trim();
    final String year = _selectedYear.trim();
    final bool isKnownBrand = homeBrands.any((BrandShowcaseItem b) => b.name == brand);
    final List<String> queryParts = <String>[
      if (!isKnownBrand && brand.isNotEmpty) brand,
      if (model.isNotEmpty) model,
      if (year.isNotEmpty) year,
    ];
    openCatalogScreen(
      context,
      brand: isKnownBrand ? brand : '',
      query: queryParts.join(' '),
    );
  }

  Future<void> _pickBrand() async {
    final String? chosen = await _showSearchablePickerSheet(
      context: context,
      title: 'اختر الماركة',
      hint: 'ابحث أو اكتب اسم الماركة...',
      options: homeBrands.map((BrandShowcaseItem b) => b.name).toList(growable: false),
      currentValue: _selectedBrand,
    );
    if (chosen == null || !mounted) return;
    setState(() {
      if (chosen != _selectedBrand) {
        _selectedBrand = chosen;
        _selectedModel = '';
        final List<String> validYears = vehicleYearsForSelection(_selectedBrand, _selectedModel);
        if (_selectedYear.isNotEmpty && !validYears.contains(_selectedYear)) {
          _selectedYear = '';
        }
      }
    });
  }

  Future<void> _pickModel() async {
    final List<String> models = vehicleModelsForBrand(_selectedBrand);
    final String? chosen = await _showSearchablePickerSheet(
      context: context,
      title: 'اختر الفئة / الموديل',
      hint: 'ابحث أو اكتب الفئة يدوياً...',
      options: models,
      currentValue: _selectedModel,
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _selectedModel = chosen;
      final List<String> validYears = vehicleYearsForSelection(_selectedBrand, _selectedModel);
      if (_selectedYear.isNotEmpty && !validYears.contains(_selectedYear)) {
        _selectedYear = '';
      }
    });
  }

  Future<void> _pickYear() async {
    final List<String> years = vehicleYearsForSelection(_selectedBrand, _selectedModel);
    final String? chosen = await _showSearchablePickerSheet(
      context: context,
      title: 'اختر سنة الصنع',
      hint: 'ابحث أو اكتب السنة (مثال: 2020)...',
      options: years,
      currentValue: _selectedYear,
      keyboardType: TextInputType.number,
    );
    if (chosen == null || !mounted) return;
    setState(() => _selectedYear = chosen);
  }

  Future<void> _scanVin() async {
    final String? vin = await scanVin(context, confirmLabel: 'بحث بهذا الرقم');
    if (vin != null && mounted) {
      setState(() {
        _searchTab = HeroSearchTab.vin;
        _search.text = vin;
        _search.selection = TextSelection.collapsed(offset: vin.length);
      });
      openCatalogScreen(context, query: vin);
    }
  }

  void _openDetails(Part part) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext routeContext) => PartDetailsScreen(partId: part.id),
      ),
    );
  }

  void _openWorkshopDetails(WorkshopDirectoryItem workshop) {
    final bool isTop = AppScope.read(context).isWorkshopTopFive(workshop);
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => WorkshopDetailsScreen(
          workshop: workshop,
          isTopWorkshop: isTop,
          onCall: () => _openPhone(workshop.phone),
          onWhatsApp: () => _openWhatsApp(workshop.whatsappPhone),
        ),
      ),
    );
  }

  Future<void> _openPhone(String phone) async {
    final Uri uri = Uri(scheme: 'tel', path: phone);
    try {
      await launchUrl(uri);
    } catch (_) {
      // The device may not have a phone app available.
    }
  }

  Future<void> _openWhatsApp(String phone) async {
    String digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.startsWith('0')) digits = '963${digits.substring(1)}';
    if (digits.length < 8) return;
    final Uri uri = Uri.parse('https://wa.me/$digits');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // WhatsApp or a compatible browser may not be available.
    }
  }

  List<Part> _previewParts(List<Part> all) {
    if (all.isEmpty) return const <Part>[];
    final List<Part> prioritized = <Part>[
      ...all.where((Part p) => p.inStock && isShowableImageUrl(p.image)),
      ...all.where((Part p) => p.inStock && !isShowableImageUrl(p.image)),
      ...all.where((Part p) => !p.inStock),
    ];
    return prioritized.take(4).toList();
  }

  void _openSpecialRequestOrLogin(AppState state) {
    if (state.isGuest) {
      state.exitGuestSession();
    } else {
      openSpecialRequest(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final AppState state = AppScope.of(context);

    if (state.pendingCatalogQuery != null) {
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        final String? query = state.takePendingCatalogQuery();
        if (query != null && mounted) {
          openCatalogScreen(context, query: query);
        }
      });
    }

    final List<Part> preview = _previewParts(state.parts);
    final List<WorkshopDirectoryItem> workshops = state.topWorkshops;

    return Column(
      children: <Widget>[
        if (_showWelcomeBanner)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
            child: _FloatingWelcomeGlassBanner(
              animation: _bannerCurved,
              onDismiss: _dismissWelcomeBanner,
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            color: p.accent,
            backgroundColor: p.panel,
            onRefresh: () => Future.wait<void>(<Future<void>>[
              state.loadParts(),
              state.loadWorkshops(),
            ]),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 104),
              children: <Widget>[
                _StaggeredSlideFade(
                  animation: _searchEntrance,
                  child: _HeroSearchCard(
                    controller: _search,
                    activeTab: _searchTab,
                    hint: _searchHint,
                    selectedBrand: _selectedBrand,
                    selectedModel: _selectedModel,
                    selectedYear: _selectedYear,
                    onTabChanged: (HeroSearchTab tab) {
                      if (tab != _searchTab) {
                        unawaited(HapticFeedback.selectionClick());
                        setState(() => _searchTab = tab);
                      }
                    },
                    onChanged: (_) => setState(() {}),
                    onClear: () {
                      _search.clear();
                      setState(() {});
                    },
                    onScan: _scanVin,
                    onPickBrand: _pickBrand,
                    onPickModel: _pickModel,
                    onPickYear: _pickYear,
                    onSubmit: () => _runSearch(),
                  ),
                ),
                const SizedBox(height: 16),
                _StaggeredSlideFade(
                  animation: _carouselEntrance,
                  child: _HeroCarouselBanner(
                    onExploreCatalog: () => openCatalogScreen(context),
                    onVinGuideAction: () {
                      setState(() => _searchTab = HeroSearchTab.vin);
                      _scanVin();
                    },
                  ),
                ),
                const SizedBox(height: 22),
                _StaggeredSlideFade(
                  animation: _brandsEntrance,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const _SectionHeading(title: 'الماركات المتوفرة'),
                      const SizedBox(height: 10),
                      _BrandsGrid(
                        onSelectBrand: (String brand) {
                          unawaited(HapticFeedback.selectionClick());
                          openCatalogScreen(context, brand: brand);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                _SectionHeading(
                  title: 'مختارات متجر اليورو',
                  actionLabel: 'عرض المزيد',
                  onAction: () => openCatalogScreen(context),
                ),
                const SizedBox(height: 10),
                _CatalogPreviewSection(
                  state: state,
                  parts: preview,
                  onOpenPart: _openDetails,
                  onViewMore: () => openCatalogScreen(context),
                ),
                const SizedBox(height: 22),
                const _SectionHeading(title: 'الورشات الأكثر شهرة'),
                const SizedBox(height: 10),
                _WorkshopsLeaderboard(
                  state: state,
                  workshops: workshops,
                  onOpenWorkshop: _openWorkshopDetails,
                ),
                const SizedBox(height: 22),
                _BottomActionCards(
                  isGuest: state.isGuest,
                  onSpecialRequest: () => _openSpecialRequestOrLogin(state),
                  onUserGuide: () => _showUserGuideSheet(context),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StaggeredSlideFade extends StatelessWidget {
  const _StaggeredSlideFade({
    required this.animation,
    required this.child,
  });

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (BuildContext context, Widget? inner) {
        final double t = animation.value.clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 35.0 * (1.0 - t)),
            child: Transform.scale(
              scale: 0.95 + 0.05 * t,
              alignment: Alignment.topCenter,
              child: inner,
            ),
          ),
        );
      },
      child: child,
    );
  }
}

class _FloatingWelcomeGlassBanner extends StatelessWidget {
  const _FloatingWelcomeGlassBanner({
    required this.animation,
    required this.onDismiss,
  });

  final Animation<double> animation;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    return SizeTransition(
      sizeFactor: animation,
      alignment: Alignment.topCenter,
      child: FadeTransition(
        opacity: animation,
        child: Center(
          child: GestureDetector(
            onTap: onDismiss,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: p.isDark ? const Color(0xCC0D1B31) : const Color(0xE0FFFFFF),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: p.isDark ? const Color(0x3D66B2FF) : const Color(0x99A9C8F5),
                    ),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: p.isDark ? const Color(0x45000000) : const Color(0x1E0A4DA2),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: <Color>[Color(0xFF0A84FF), Color(0xFFD99B26)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(Icons.auto_awesome_rounded, color: Colors.white, size: 15),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'أهلاً بك في اليورو — توصيل مجاني لكل المحافظات',
                          style: TextStyle(
                            color: p.text,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            height: 1.35,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.close_rounded, color: p.muted, size: 16),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final String? action = actionLabel;
    final VoidCallback? tap = onAction;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              color: p.text,
              fontSize: 17,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
        ),
        if (action != null && tap != null)
          TextButton(
            onPressed: tap,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  action,
                  style: TextStyle(
                    color: p.primary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(Icons.chevron_left_rounded, size: 18, color: p.primary),
              ],
            ),
          ),
      ],
    );
  }
}

class _HeroSearchCard extends StatelessWidget {
  const _HeroSearchCard({
    required this.controller,
    required this.activeTab,
    required this.hint,
    required this.selectedBrand,
    required this.selectedModel,
    required this.selectedYear,
    required this.onTabChanged,
    required this.onChanged,
    required this.onClear,
    required this.onScan,
    required this.onPickBrand,
    required this.onPickModel,
    required this.onPickYear,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final HeroSearchTab activeTab;
  final String hint;
  final String selectedBrand;
  final String selectedModel;
  final String selectedYear;
  final ValueChanged<HeroSearchTab> onTabChanged;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onScan;
  final VoidCallback onPickBrand;
  final VoidCallback onPickModel;
  final VoidCallback onPickYear;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final bool modelMode = activeTab == HeroSearchTab.model;
    return Panel(
      radius: 22,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              color: p.track,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.isDark ? const Color(0x14FFFFFF) : p.line),
            ),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Row(
                children: <Widget>[
                  _HeroTabChip(
                    label: 'اسم القطعة',
                    selected: activeTab == HeroSearchTab.part,
                    onTap: () => onTabChanged(HeroSearchTab.part),
                  ),
                  const SizedBox(width: 4),
                  _HeroTabChip(
                    label: 'رقم الشاصي',
                    selected: activeTab == HeroSearchTab.vin,
                    onTap: () => onTabChanged(HeroSearchTab.vin),
                  ),
                  const SizedBox(width: 4),
                  _HeroTabChip(
                    label: 'الموديل',
                    selected: activeTab == HeroSearchTab.model,
                    onTap: () => onTabChanged(HeroSearchTab.model),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (modelMode) ...<Widget>[
            _VehiclePickerField(
              label: 'الماركة',
              placeholder: 'اختر الماركة...',
              value: selectedBrand,
              icon: Icons.directions_car_outlined,
              onTap: onPickBrand,
            ),
            const SizedBox(height: 8),
            _VehiclePickerField(
              label: 'الفئة',
              placeholder: 'اختر الفئة أو الموديل...',
              value: selectedModel,
              icon: Icons.category_outlined,
              onTap: onPickModel,
            ),
            const SizedBox(height: 8),
            _VehiclePickerField(
              label: 'سنة الصنع',
              placeholder: 'اختر سنة الصنع...',
              value: selectedYear,
              icon: Icons.calendar_today_outlined,
              onTap: onPickYear,
            ),
          ] else
            Row(
              children: <Widget>[
                Expanded(
                  child: FieldShell(
                    radius: 14,
                    child: TextField(
                      controller: controller,
                      onChanged: onChanged,
                      onSubmitted: (_) => onSubmit(),
                      textInputAction: TextInputAction.search,
                      style: TextStyle(color: p.text, fontSize: 14.5),
                      cursorColor: p.accent,
                      decoration: InputDecoration(
                        hintText: tr(hint),
                        hintStyle: TextStyle(color: p.placeholder, fontSize: 13.5),
                        prefixIcon: Icon(Icons.search_rounded, color: p.placeholder, size: 20),
                        suffixIcon: controller.text.isEmpty
                            ? null
                            : IconButton(
                                onPressed: onClear,
                                tooltip: tr('مسح البحث'),
                                icon: Icon(Icons.close_rounded, color: p.muted, size: 19),
                              ),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: tr('مسح رقم الشاصي بالكاميرا'),
                  child: Material(
                    color: p.accent.withValues(alpha: p.isDark ? 0.18 : 0.10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(color: p.accent.withValues(alpha: 0.30)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onScan,
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(Icons.document_scanner_outlined, color: p.primary, size: 22),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton.icon(
              onPressed: onSubmit,
              style: FilledButton.styleFrom(
                backgroundColor: p.accent,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                textStyle: const TextStyle(
                  fontFamily: appFont,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              icon: const Icon(Icons.search_rounded, size: 20),
              label: Text(modelMode ? 'بحث عن المركبة' : 'بحث'),
            ),
          ),
        ],
      ),
    );
  }
}

class _VehiclePickerField extends StatelessWidget {
  const _VehiclePickerField({
    required this.label,
    required this.placeholder,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String placeholder;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final bool hasValue = value.trim().isNotEmpty;
    return Material(
      color: p.fieldBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: hasValue ? p.accent.withValues(alpha: 0.45) : p.fieldLine),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 19, color: hasValue ? p.primary : p.placeholder),
              const SizedBox(width: 10),
              Text(
                label,
                style: TextStyle(
                  color: p.muted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  hasValue ? value : placeholder,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    color: hasValue ? p.text : p.placeholder,
                    fontSize: 13.5,
                    fontWeight: hasValue ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}

Future<String?> _showSearchablePickerSheet({
  required BuildContext context,
  required String title,
  required String hint,
  required List<String> options,
  required String currentValue,
  TextInputType keyboardType = TextInputType.text,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext sheetContext) {
      return _SearchablePickerSheet(
        title: title,
        hint: hint,
        options: options,
        currentValue: currentValue,
        keyboardType: keyboardType,
      );
    },
  );
}

class _SearchablePickerSheet extends StatefulWidget {
  const _SearchablePickerSheet({
    required this.title,
    required this.hint,
    required this.options,
    required this.currentValue,
    required this.keyboardType,
  });

  final String title;
  final String hint;
  final List<String> options;
  final String currentValue;
  final TextInputType keyboardType;

  @override
  State<_SearchablePickerSheet> createState() => _SearchablePickerSheetState();
}

class _SearchablePickerSheetState extends State<_SearchablePickerSheet> {
  final TextEditingController _filter = TextEditingController();

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final String query = _filter.text.trim();
    final String lower = query.toLowerCase();
    final List<String> filtered = query.isEmpty
        ? widget.options
        : widget.options
            .where((String item) => item.toLowerCase().contains(lower))
            .toList(growable: false);
    final bool hasExactMatch = widget.options.any((String item) => item.toLowerCase() == lower);
    final double maxSheetHeight = MediaQuery.sizeOf(context).height * 0.72;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxSheetHeight),
        child: Material(
          color: p.panel,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            side: BorderSide(color: p.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.muted.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      widget.title,
                      style: TextStyle(
                        color: p.text,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (widget.currentValue.isNotEmpty)
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(''),
                      child: Text(
                        'مسح',
                        style: TextStyle(color: p.errText, fontWeight: FontWeight.w700),
                      ),
                    ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: p.muted),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: FieldShell(
                radius: 14,
                child: TextField(
                  controller: _filter,
                  autofocus: false,
                  keyboardType: widget.keyboardType,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (String value) {
                    final String clean = value.trim();
                    if (clean.isNotEmpty) {
                      Navigator.of(context).pop(clean);
                    }
                  },
                  style: TextStyle(color: p.text, fontSize: 14),
                  cursorColor: p.accent,
                  decoration: InputDecoration(
                    hintText: tr(widget.hint),
                    hintStyle: TextStyle(color: p.placeholder, fontSize: 13.5),
                    prefixIcon: Icon(Icons.search_rounded, color: p.placeholder, size: 20),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _filter.clear();
                              setState(() {});
                            },
                            icon: Icon(Icons.close_rounded, color: p.muted, size: 18),
                          ),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
              ),
            ),
            if (query.isNotEmpty && !hasExactMatch)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Material(
                  color: p.accent.withValues(alpha: 0.12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: p.accent.withValues(alpha: 0.35)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.of(context).pop(query),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      child: Row(
                        children: <Widget>[
                          Icon(Icons.edit_note_rounded, color: p.primary, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'استخدام: $query',
                              style: TextStyle(
                                color: p.primary,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Icon(Icons.check_rounded, color: p.primary, size: 18),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Flexible(
              child: filtered.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        query.isEmpty
                            ? 'لا توجد خيارات محددة، يمكنك الكتابة يدوياً أعلاه.'
                            : 'لا توجد نتائج مطابقة، اضغط على «استخدام» أعلاه لاعتماد إدخالك.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.muted, fontSize: 13.5),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 18),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => Divider(height: 1, color: p.line.withValues(alpha: 0.6)),
                      itemBuilder: (BuildContext context, int index) {
                        final String option = filtered[index];
                        final bool selected = option == widget.currentValue;
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          title: Text(
                            option,
                            style: TextStyle(
                              color: selected ? p.primary : p.text,
                              fontSize: 14.5,
                              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                            ),
                          ),
                          trailing: selected
                              ? Icon(Icons.check_circle_rounded, color: p.primary, size: 20)
                              : null,
                          onTap: () => Navigator.of(context).pop(option),
                        );
                      },
                    ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _HeroTabChip extends StatelessWidget {
  const _HeroTabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    return Expanded(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
            decoration: BoxDecoration(
              color: selected ? (p.isDark ? p.accent : Colors.white) : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: selected
                  ? <BoxShadow>[
                      BoxShadow(
                        color: p.isDark ? const Color(0x40000000) : const Color(0x180F172A),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : const <BoxShadow>[],
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected ? (p.isDark ? Colors.white : p.primary) : p.muted,
                fontSize: 12.2,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroCarouselBanner extends StatefulWidget {
  const _HeroCarouselBanner({
    required this.onExploreCatalog,
    required this.onVinGuideAction,
  });

  final VoidCallback onExploreCatalog;
  final VoidCallback onVinGuideAction;

  @override
  State<_HeroCarouselBanner> createState() => _HeroCarouselBannerState();
}

class _HeroCarouselBannerState extends State<_HeroCarouselBanner> {
  late final PageController _pageController = PageController(viewportFraction: 0.94);
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final List<_HeroBannerSlide> slides = <_HeroBannerSlide>[
      _HeroBannerSlide(
        badge: 'اليورو لقطع الغيار',
        badgeIcon: Icons.verified_rounded,
        title: 'قطع غيار ألمانية',
        subtitle: 'قطع غيار أصلية ومستعملة مكفولة مع توصيل مجاني لجميع المحافظات السورية.',
        ctaLabel: 'متجر اليورو',
        ctaIcon: Icons.storefront_rounded,
        onTap: widget.onExploreCatalog,
      ),
      _HeroBannerSlide(
        badge: 'دليل رقم الشاصي (VIN)',
        badgeIcon: Icons.qr_code_scanner_rounded,
        title: 'ابحث برقم الشاصي لضمان توافق 100%',
        subtitle: 'رقم الشاصي المكوّن من 17 خانة يطابق القطعة الصحيحة لسيارتك بدقة تامة.',
        ctaLabel: 'مسح أو إدخال الشاصي',
        ctaIcon: Icons.document_scanner_outlined,
        onTap: widget.onVinGuideAction,
      ),
      const _HeroBannerSlide(
        badge: 'مزايا المسوّقين والورشات',
        badgeIcon: Icons.workspace_premium_rounded,
        title: 'ميزات تطبيق اليورو',
        subtitle: 'عمولة 2% للمسوّقين على المبيعات، كاش باك للورشات حتى 15%، وتوفير طلبات القطع الخاصة.',
      ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          height: 216,
          child: PageView.builder(
            controller: _pageController,
            padEnds: false,
            itemCount: slides.length,
            onPageChanged: (int index) => setState(() => _currentPage = index),
            itemBuilder: (BuildContext context, int index) {
              final bool isLast = index == slides.length - 1;
              return Padding(
                padding: EdgeInsetsDirectional.only(end: isLast ? 0 : 10),
                child: _HeroCarouselCard(slide: slides[index]),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List<Widget>.generate(slides.length, (int index) {
            final bool active = index == _currentPage;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: active ? 22 : 7,
              height: 7,
              decoration: BoxDecoration(
                color: active ? p.accent : p.muted.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
              ),
            );
          }),
        ),
      ],
    );
  }
}

class _HeroBannerSlide {
  const _HeroBannerSlide({
    required this.badge,
    required this.badgeIcon,
    required this.title,
    required this.subtitle,
    this.ctaLabel,
    this.ctaIcon,
    this.onTap,
  });

  final String badge;
  final IconData badgeIcon;
  final String title;
  final String subtitle;
  final String? ctaLabel;
  final IconData? ctaIcon;
  final VoidCallback? onTap;
}

class _HeroCarouselCard extends StatefulWidget {
  const _HeroCarouselCard({required this.slide});

  final _HeroBannerSlide slide;

  @override
  State<_HeroCarouselCard> createState() => _HeroCarouselCardState();
}

class _HeroCarouselCardState extends State<_HeroCarouselCard> with TickerProviderStateMixin {
  late final AnimationController _sheenController;
  late final AnimationController _springController;

  double _tiltX = 0.0;
  double _tiltY = 0.0;
  double _scale = 1.0;
  double _springStartX = 0.0;
  double _springStartY = 0.0;
  double _springStartScale = 1.0;

  @override
  void initState() {
    super.initState();
    _sheenController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    );
    _springController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..addListener(() {
        final double t = Curves.easeOutBack.transform(_springController.value).clamp(0.0, 1.25);
        setState(() {
          _tiltX = _springStartX * (1.0 - t);
          _tiltY = _springStartY * (1.0 - t);
          _scale = _springStartScale + (1.0 - _springStartScale) * t.clamp(0.0, 1.0);
        });
      });
    unawaited(_sheenController.forward());
  }

  @override
  void dispose() {
    _sheenController.dispose();
    _springController.dispose();
    super.dispose();
  }

  void _updateTilt(Offset localPosition) {
    final RenderObject? ro = context.findRenderObject();
    if (ro is! RenderBox || !ro.hasSize || ro.size.width <= 0 || ro.size.height <= 0) {
      return;
    }
    _springController.stop();
    final double nx = ((localPosition.dx / ro.size.width) * 2.0 - 1.0).clamp(-1.0, 1.0);
    final double ny = ((localPosition.dy / ro.size.height) * 2.0 - 1.0).clamp(-1.0, 1.0);
    setState(() {
      _tiltY = -nx * 0.055;
      _tiltX = ny * 0.045;
      _scale = 0.988;
    });
  }

  void _releaseTilt({bool replaySheen = false}) {
    _springStartX = _tiltX;
    _springStartY = _tiltY;
    _springStartScale = _scale;
    unawaited(_springController.forward(from: 0.0));
    if (replaySheen && !_sheenController.isAnimating) {
      unawaited(_sheenController.forward(from: 0.0));
    }
  }

  @override
  Widget build(BuildContext context) {
    final _HeroBannerSlide slide = widget.slide;
    final String? ctaLabel = slide.ctaLabel;
    final IconData? ctaIcon = slide.ctaIcon;
    final VoidCallback? onTap = slide.onTap;
    final bool hasCta = ctaLabel != null && onTap != null;

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (PointerDownEvent event) => _updateTilt(event.localPosition),
      onPointerMove: (PointerMoveEvent event) => _updateTilt(event.localPosition),
      onPointerUp: (_) => _releaseTilt(replaySheen: true),
      onPointerCancel: (_) => _releaseTilt(),
      child: Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()
          ..setEntry(3, 2, 0.001)
          ..rotateX(_tiltX)
          ..rotateY(_tiltY)
          ..scaleByDouble(_scale, _scale, 1.0, 1.0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Image.asset(
                'assets/images/hero_euro_card.png',
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.high,
              ),
              Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _sheenController,
                      builder: (BuildContext context, Widget? _) {
                        final double v = Curves.easeInOutCubic.transform(_sheenController.value);
                        if (v <= 0.0 || v >= 1.0) {
                          return const SizedBox.shrink();
                        }
                        final double shift = -1.3 + 2.6 * v;
                        return FractionalTranslation(
                          translation: Offset(shift, 0),
                          child: Transform.rotate(
                            angle: -math.pi / 7,
                            child: Center(
                              child: Container(
                                width: 130,
                                height: 340,
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.centerLeft,
                                    end: Alignment.centerRight,
                                    colors: <Color>[
                                      Color(0x00FFFFFF),
                                      Color(0x164DA3FF),
                                      Color(0x22F6CE72),
                                      Color(0x14FFFFFF),
                                      Color(0x00FFFFFF),
                                    ],
                                    stops: <double>[0.0, 0.28, 0.5, 0.72, 1.0],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: hasCta ? MainAxisAlignment.spaceBetween : MainAxisAlignment.start,
                    children: <Widget>[
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(slide.badgeIcon, color: Colors.white, size: 13.5),
                                const SizedBox(width: 5),
                                Text(
                                  slide.badge,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(height: hasCta ? 8 : 14),
                          Text(
                            slide.title,
                            maxLines: 2,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: hasCta ? 15.5 : 17.5,
                              fontWeight: FontWeight.w800,
                              height: 1.25,
                            ),
                          ),
                          SizedBox(height: hasCta ? 4 : 8),
                          Text(
                            slide.subtitle,
                            maxLines: hasCta ? 3 : 4,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.92),
                              fontSize: hasCta ? 12 : 13,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                      if (hasCta)
                        FilledButton.icon(
                          onPressed: onTap,
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xFF0A4DA2),
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            minimumSize: const Size(0, 38),
                            shape: const StadiumBorder(),
                            textStyle: const TextStyle(
                              fontFamily: appFont,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          icon: Icon(ctaIcon ?? Icons.arrow_forward_rounded, size: 17),
                          label: Text(ctaLabel),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
    );
  }
}

class _BrandsGrid extends StatelessWidget {
  const _BrandsGrid({required this.onSelectBrand});

  final ValueChanged<String> onSelectBrand;

  @override
  Widget build(BuildContext context) {
    final List<BrandShowcaseItem> firstRow = homeBrands.sublist(0, 3);
    final List<BrandShowcaseItem> secondRow = homeBrands.sublist(3, 6);
    return Column(
      children: <Widget>[
        _buildRow(firstRow),
        const SizedBox(height: 10),
        _buildRow(secondRow),
      ],
    );
  }

  Widget _buildRow(List<BrandShowcaseItem> items) {
    return Row(
      children: <Widget>[
        for (int i = 0; i < items.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: _BrandLogoCard(
              brand: items[i],
              onTap: () => onSelectBrand(items[i].name),
            ),
          ),
        ],
      ],
    );
  }
}

class _BrandLogoCard extends StatelessWidget {
  const _BrandLogoCard({required this.brand, required this.onTap});

  final BrandShowcaseItem brand;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    return Semantics(
      button: true,
      label: brand.name,
      child: Container(
        height: 82,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: p.isDark ? const Color(0x33FFFFFF) : const Color(0xFFDCE4F0),
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x140F172A),
              blurRadius: 14,
              offset: Offset(0, 5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Center(
                child: Image.asset(
                  brand.assetPath,
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CatalogPreviewSection extends StatelessWidget {
  const _CatalogPreviewSection({
    required this.state,
    required this.parts,
    required this.onOpenPart,
    required this.onViewMore,
  });

  final AppState state;
  final List<Part> parts;
  final ValueChanged<Part> onOpenPart;
  final VoidCallback onViewMore;

  @override
  Widget build(BuildContext context) {
    if (!state.partsLoaded) {
      final String? error = state.partsError;
      if (error != null) {
        return NoticeBanner(
          message: error,
          kind: NoticeKind.error,
          onRetry: () => state.loadParts(),
        );
      }
      return const LoadingBlock(message: 'جارٍ تحميل المختارات...');
    }

    if (parts.isEmpty) {
      return const EmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'لا توجد قطع في متجر اليورو حالياً',
        message: 'اسحب للأسفل للتحديث أو اطلب قطعة خاصة.',
      );
    }

    final List<Widget> rows = <Widget>[];
    for (int i = 0; i < parts.length; i += 2) {
      final Part left = parts[i];
      final Part? right = i + 1 < parts.length ? parts[i + 1] : null;
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: CompactPartCard(
                  part: left,
                  onTap: () => onOpenPart(left),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: right == null
                    ? const SizedBox.shrink()
                    : CompactPartCard(
                        part: right,
                        onTap: () => onOpenPart(right),
                      ),
              ),
            ],
          ),
        ),
      );
      if (i + 2 < parts.length) {
        rows.add(const SizedBox(height: 10));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ...rows,
        const SizedBox(height: 12),
        SecondaryButton(
          label: 'عرض المزيد',
          icon: Icons.grid_view_rounded,
          onPressed: onViewMore,
        ),
      ],
    );
  }
}

class CompactPartCard extends StatelessWidget {
  const CompactPartCard({super.key, required this.part, required this.onTap});

  final Part part;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final AppState state = AppScope.of(context);
    final int qty = state.qtyInCart(part.id);
    final String? imageUrl = part.image;
    final bool hasImage = imageUrl != null && isShowableImageUrl(imageUrl);

    return Panel(
      radius: 18,
      padding: const EdgeInsets.all(10),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (hasImage)
            PartImage(url: imageUrl, aspectRatio: 1.38, radius: 12)
          else
            AspectRatio(
              aspectRatio: 1.38,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: p.glass2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.line),
                ),
                child: Center(
                  child: Icon(
                    Icons.settings_suggest_outlined,
                    size: 34,
                    color: p.muted.withValues(alpha: 0.55),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: p.accent.withValues(alpha: p.isDark ? 0.18 : 0.10),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              part.displayBrand.isEmpty ? 'EURO' : part.displayBrand,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.primary,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            part.displayName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.text,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
          const Spacer(),
          const SizedBox(height: 8),
          Text(
            formatUsd(part.price),
            style: TextStyle(
              color: p.text,
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 8),
          _compactAction(context, state, p, qty),
        ],
      ),
    );
  }

  Widget _compactAction(BuildContext context, AppState state, Palette p, int qty) {
    if (state.isGuest && !part.inStock) {
      return SizedBox(
        width: double.infinity,
        height: 36,
        child: FilledButton.icon(
          onPressed: () {
            state.exitGuestSession();
            Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
          },
          style: FilledButton.styleFrom(
            backgroundColor: p.accent,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            textStyle: const TextStyle(fontFamily: appFont, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          icon: const Icon(Icons.travel_explore_rounded, size: 16),
          label: const Text('اطلب الآن'),
        ),
      );
    }

    if (!part.inStock) {
      return SizedBox(
        width: double.infinity,
        height: 36,
        child: OutlinedButton(
          onPressed: () => openSpecialRequestForPart(context, part),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            side: BorderSide(color: p.line),
            textStyle: const TextStyle(fontFamily: appFont, fontSize: 12, fontWeight: FontWeight.w700),
          ),
          child: const Text('اطلبها الآن'),
        ),
      );
    }

    if (state.isGuest || qty <= 0) {
      final VoidCallback onAdd = state.isGuest
          ? () {
              state.exitGuestSession();
              Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
            }
          : () => addPartToCart(context, part);
      void onBuy() => buyPartNow(context, part);

      return SizedBox(
        width: double.infinity,
        height: 36,
        child: Row(
          children: <Widget>[
            Expanded(
              flex: 13,
              child: SizedBox(
                height: 36,
                child: OutlinedButton(
                  onPressed: onAdd,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: p.accent.withValues(alpha: p.isDark ? 0.14 : 0.08),
                    foregroundColor: p.primary,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    side: BorderSide(color: p.accent.withValues(alpha: 0.35)),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: const <Widget>[
                        Icon(Icons.add_shopping_cart_rounded, size: 14),
                        SizedBox(width: 4),
                        Text(
                          'إضافة للسلة',
                          style: TextStyle(fontFamily: appFont, fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 8,
              child: SizedBox(
                height: 36,
                child: FilledButton(
                  onPressed: onBuy,
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'شراء',
                      style: TextStyle(fontFamily: appFont, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: p.accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: p.accent.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          IconButton(
            onPressed: () => state.decrementCart(part.id),
            tooltip: 'إنقاص الكمية',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            icon: Icon(Icons.remove_rounded, size: 17, color: p.text),
          ),
          Text(
            '$qty',
            style: TextStyle(color: p.primary, fontSize: 14, fontWeight: FontWeight.w800),
          ),
          IconButton(
            onPressed: qty < part.maxOrderQty ? () => addPartToCart(context, part) : null,
            tooltip: 'زيادة الكمية',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            icon: Icon(
              Icons.add_rounded,
              size: 17,
              color: qty < part.maxOrderQty ? p.primary : p.muted.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkshopsLeaderboard extends StatelessWidget {
  const _WorkshopsLeaderboard({
    required this.state,
    required this.workshops,
    required this.onOpenWorkshop,
  });

  final AppState state;
  final List<WorkshopDirectoryItem> workshops;
  final ValueChanged<WorkshopDirectoryItem> onOpenWorkshop;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    if (!state.workshopsLoaded && state.workshopsLoading) {
      return const LoadingBlock(message: 'جارٍ تحميل أبرز الورشات...');
    }

    if (workshops.isEmpty) {
      return Panel(
        radius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Row(
          children: <Widget>[
            Icon(Icons.handyman_outlined, color: p.muted, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                state.workshopsError ?? 'لا توجد ورشات ظاهرة في الدليل حالياً.',
                style: TextStyle(color: p.muted, fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: 194,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: workshops.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (BuildContext context, int index) {
          final WorkshopDirectoryItem workshop = workshops[index];
          return _WorkshopRankCard(
            rank: index + 1,
            workshop: workshop,
            isTopWorkshop: state.isWorkshopTopFive(workshop),
            onTap: () => onOpenWorkshop(workshop),
          );
        },
      ),
    );
  }
}

class _WorkshopRankCard extends StatelessWidget {
  const _WorkshopRankCard({
    required this.rank,
    required this.workshop,
    required this.isTopWorkshop,
    required this.onTap,
  });

  final int rank;
  final WorkshopDirectoryItem workshop;
  final bool isTopWorkshop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final String? avatarUrl = workshop.avatarUrl;
    final bool hasAvatar = avatarUrl != null && avatarUrl.isNotEmpty;

    return SizedBox(
      width: 164,
      child: Panel(
        radius: 18,
        padding: const EdgeInsets.all(12),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                _RankBadge(rank: rank),
                const Spacer(),
                if (workshop.pulledPartsCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: p.glass2,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${workshop.pulledPartsCount} قطعة',
                      style: TextStyle(color: p.muted, fontSize: 10.5, fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: CircleAvatar(
                radius: 23,
                backgroundColor: p.accent.withValues(alpha: 0.12),
                backgroundImage: hasAvatar ? NetworkImage(avatarUrl) : null,
                child: hasAvatar
                    ? null
                    : Icon(Icons.home_repair_service_rounded, color: p.primary, size: 21),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(
                  child: Text(
                    workshop.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.text,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (workshop.isCommercialVerified || isTopWorkshop) ...<Widget>[
                  const SizedBox(width: 4),
                  WorkshopBadgesRow(
                    isCommercialVerified: workshop.isCommercialVerified,
                    isTopWorkshop: isTopWorkshop,
                    size: 14.5,
                    spacing: 2.5,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(Icons.location_on_outlined, size: 12.5, color: p.muted),
                const SizedBox(width: 2),
                Flexible(
                  child: Text(
                    workshop.city.isEmpty ? 'سوريا' : workshop.city,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: p.muted, fontSize: 11.5),
                  ),
                ),
              ],
            ),
            const Spacer(),
            SizedBox(
              height: 32,
              child: OutlinedButton(
                onPressed: onTap,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  backgroundColor: p.accent.withValues(alpha: p.isDark ? 0.14 : 0.06),
                  foregroundColor: p.primary,
                  side: BorderSide(color: p.accent.withValues(alpha: 0.25)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  textStyle: const TextStyle(
                    fontFamily: appFont,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('ملف الورشة'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge({required this.rank});

  final int rank;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final Color bg;
    final Color fg;
    switch (rank) {
      case 1:
        bg = const Color(0xFFF59E0B);
        fg = const Color(0xFF1F1400);
        break;
      case 2:
        bg = const Color(0xFFCBD5E1);
        fg = const Color(0xFF0F172A);
        break;
      case 3:
        bg = const Color(0xFFCD7F32);
        fg = Colors.white;
        break;
      default:
        bg = p.glass2;
        fg = p.muted;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9),
        boxShadow: rank <= 3
            ? <BoxShadow>[
                BoxShadow(
                  color: bg.withValues(alpha: 0.35),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : const <BoxShadow>[],
      ),
      child: Text(
        '#$rank',
        textDirection: TextDirection.ltr,
        style: TextStyle(
          color: fg,
          fontSize: 11.5,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _BottomActionCards extends StatelessWidget {
  const _BottomActionCards({
    required this.isGuest,
    required this.onSpecialRequest,
    required this.onUserGuide,
  });

  final bool isGuest;
  final VoidCallback onSpecialRequest;
  final VoidCallback onUserGuide;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: Panel(
              radius: 20,
              padding: const EdgeInsets.all(14),
              color: p.accent.withValues(alpha: p.isDark ? 0.16 : 0.09),
              borderColor: p.accent.withValues(alpha: 0.45),
              onTap: onSpecialRequest,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: p.accent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.travel_explore_rounded, color: Colors.white, size: 20),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'ما لقيت القطعة؟',
                    style: TextStyle(
                      color: p.text,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    isGuest ? 'سجّل الدخول واطلبها لنوفرها لك' : 'اطلبها الآن ونوفرها لك',
                    style: TextStyle(
                      color: p.muted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Panel(
              radius: 20,
              padding: const EdgeInsets.all(14),
              onTap: onUserGuide,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: p.glass2,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: p.line),
                    ),
                    child: Icon(Icons.menu_book_rounded, color: p.primary, size: 20),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'دليل المستخدم',
                    style: TextStyle(
                      color: p.text,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'طريقة البحث والطلب بسهولة',
                    style: TextStyle(
                      color: p.muted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void _showUserGuideSheet(BuildContext context) {
  final Palette p = Palette.of(context);
  final AppState state = AppScope.read(context);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: p.accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.menu_book_rounded, color: p.primary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'دليل المستخدم',
                            style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            'خطوات سريعة لاستخدام تطبيق اليورو',
                            style: TextStyle(color: p.muted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const _GuideStep(
                  number: '1',
                  title: 'ابحث بالطريقة الأنسب لك',
                  description: 'استخدم تبويبات البحث أعلى الشاشة للبحث باسم أو رقم القطعة (OEM)، أو برقم الشاصيه (VIN)، أو بالموديل والسنة.',
                ),
                const _GuideStep(
                  number: '2',
                  title: 'امسح رقم الشاصيه بالكاميرا',
                  description: 'اضغط على أيقونة المسح الضوئي لقراءة رقم الشاصيه مباشرة من السيارة أو الاستمارة دون كتابة يدوية.',
                ),
                const _GuideStep(
                  number: '3',
                  title: 'أضف للسلة وأتمم الطلب',
                  description: 'أضف القطع للسلة واختر عنوان التسليم وطريقة الدفع المناسبة (نقداً عند الاستلام، شام كاش، أو دفتر الدين للورش المعتمدة).',
                ),
                const _GuideStep(
                  number: '4',
                  title: 'اطلب القطع غير المتوفرة',
                  description: 'إذا لم تجد القطعة في متجر اليورو، استخدم بطاقة «ما لقيت القطعة؟» لرفع طلب خاص وسنؤمّنها ونسعّرها لك.',
                ),
                const SizedBox(height: 16),
                if (!state.isGuest)
                  PrimaryButton(
                    label: 'فتح مركز الدعم الفني',
                    icon: Icons.support_agent_rounded,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(builder: (_) => const SupportScreen()),
                      );
                    },
                  )
                else
                  SecondaryButton(
                    label: 'إغلاق',
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _GuideStep extends StatelessWidget {
  const _GuideStep({
    required this.number,
    required this.title,
    required this.description,
  });

  final String number;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: p.accent.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Text(
              number,
              style: TextStyle(color: p.primary, fontSize: 13, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyle(color: p.text, fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: TextStyle(color: p.muted, fontSize: 12.5, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
