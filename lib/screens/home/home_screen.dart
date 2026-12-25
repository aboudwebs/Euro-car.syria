// Redesigned Home Screen (landing marketplace experience for EURO / اليورو).
//
// Top-to-bottom sections:
// 1. Hero Search Card (3 tabs: اسم/رقم القطعة, رقم الشاسيه, الموديل + camera scan + solid blue بحث button)
// 2. Brand Intro Banner (كرت التعريف + تصفح الكتالوج CTA)
// 3. Top 6 Car Brands 3x2 Grid (الماركات المتوفرة: Mercedes-Benz, BMW, Audi, Range Rover, Volkswagen, Jaguar)
// 4. Catalog Preview (مختارات الكتالوج: 4 compact cards + عرض المزيد)
// 5. Top Workshops Leaderboard (الورشات الأكثر سحباً with #1 Gold / #2 Silver / #3 Bronze badges)
// 6. Bottom Support & Special Request Cards (ما لقيت القطعة؟ + دليل المستخدم)

import 'package:flutter/material.dart' hide Text;
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/models.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../widgets/feedback.dart';
import '../../widgets/inputs.dart';
import '../../widgets/panel.dart';
import '../../widgets/part_image.dart';
import '../../widgets/tx.dart';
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

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _search = TextEditingController();
  HeroSearchTab _searchTab = HeroSearchTab.part;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _searchHint => switch (_searchTab) {
    HeroSearchTab.part => 'ابحث باسم القطعة أو رقمها (OEM)...',
    HeroSearchTab.vin => 'أدخل رقم الشاصيه (VIN) المكون من 17 خانة',
    HeroSearchTab.model => 'أدخل موديل السيارة أو السنة (مثال: E350, 2020)...',
  };

  void _runSearch([String? overrideQuery]) {
    FocusManager.instance.primaryFocus?.unfocus();
    final String query = (overrideQuery ?? _search.text).trim();
    openCatalogScreen(context, query: query);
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
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => WorkshopDetailsScreen(
          workshop: workshop,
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

    return RefreshIndicator(
      color: p.accent,
      backgroundColor: p.panel,
      onRefresh: () => Future.wait<void>(<Future<void>>[
        state.loadParts(),
        state.loadWorkshops(),
      ]),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: <Widget>[
          _HeroSearchCard(
            controller: _search,
            activeTab: _searchTab,
            hint: _searchHint,
            onTabChanged: (HeroSearchTab tab) => setState(() => _searchTab = tab),
            onChanged: (_) => setState(() {}),
            onClear: () {
              _search.clear();
              setState(() {});
            },
            onScan: _scanVin,
            onSubmit: () => _runSearch(),
          ),
          const SizedBox(height: 16),
          _BrandIntroBanner(
            onExplore: () => openCatalogScreen(context),
          ),
          const SizedBox(height: 22),
          const _SectionHeading(title: 'الماركات المتوفرة'),
          const SizedBox(height: 10),
          _BrandsGrid(
            onSelectBrand: (String brand) => openCatalogScreen(context, brand: brand),
          ),
          const SizedBox(height: 22),
          _SectionHeading(
            title: 'مختارات الكتالوج',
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
          const _SectionHeading(title: 'الورشات الأكثر سحباً'),
          const SizedBox(height: 10),
          _WorkshopsLeaderboard(
            state: state,
            workshops: workshops,
            onOpenWorkshop: _openWorkshopDetails,
          ),
          const SizedBox(height: 22),
          _BottomActionCards(
            isGuest: state.isGuest,
            onSpecialRequest: () {
              if (state.isGuest) {
                state.exitGuestSession();
              } else {
                openSpecialRequest(context);
              }
            },
            onUserGuide: () => _showUserGuideSheet(context),
          ),
        ],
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
    required this.onTabChanged,
    required this.onChanged,
    required this.onClear,
    required this.onScan,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final HeroSearchTab activeTab;
  final String hint;
  final ValueChanged<HeroSearchTab> onTabChanged;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final VoidCallback onScan;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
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
                    label: 'اسم/رقم القطعة',
                    selected: activeTab == HeroSearchTab.part,
                    onTap: () => onTabChanged(HeroSearchTab.part),
                  ),
                  const SizedBox(width: 4),
                  _HeroTabChip(
                    label: 'رقم الشاسيه',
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
              label: const Text('بحث'),
            ),
          ),
        ],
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

class _BrandIntroBanner extends StatelessWidget {
  const _BrandIntroBanner({required this.onExplore});

  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: <Color>[
            Color(0xFF0A1D3B),
            Color(0xFF0E4494),
            Color(0xFF007AFF),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x38007AFF),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: <Widget>[
          PositionedDirectional(
            end: -18,
            bottom: -22,
            child: Icon(
              Icons.directions_car_filled_rounded,
              size: 132,
              color: Colors.white.withValues(alpha: 0.08),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(Icons.verified_rounded, color: Colors.white, size: 14),
                          SizedBox(width: 5),
                          Text(
                            'اليورو لقطع الغيار',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'قطع غيار أصلية ومستعملة مكفولة',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'جودة أوروبية معتمدة للسيارات الحديثة مع توصيل سريع وموثوق إلى جميع المحافظات السورية.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: onExplore,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF0A4DA2),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    minimumSize: const Size(0, 40),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontFamily: appFont,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: const Icon(Icons.storefront_rounded, size: 18),
                  label: const Text('تصفح الكتالوج'),
                ),
              ],
            ),
          ),
        ],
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
        title: 'لا توجد قطع في الكتالوج حالياً',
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
                child: _CompactPartCard(
                  part: left,
                  onTap: () => onOpenPart(left),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: right == null
                    ? const SizedBox.shrink()
                    : _CompactPartCard(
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

class _CompactPartCard extends StatelessWidget {
  const _CompactPartCard({required this.part, required this.onTap});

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
    if (state.isGuest) {
      return SizedBox(
        width: double.infinity,
        height: 36,
        child: FilledButton.icon(
          onPressed: state.exitGuestSession,
          style: FilledButton.styleFrom(
            backgroundColor: p.accent,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            textStyle: const TextStyle(fontFamily: appFont, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          icon: Icon(part.inStock ? Icons.add_rounded : Icons.travel_explore_rounded, size: 16),
          label: Text(part.inStock ? 'أضف للسلة' : 'اطلب الآن'),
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

    if (qty <= 0) {
      return SizedBox(
        width: double.infinity,
        height: 36,
        child: FilledButton.icon(
          onPressed: () => addPartToCart(context, part),
          style: FilledButton.styleFrom(
            backgroundColor: p.accent,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            textStyle: const TextStyle(fontFamily: appFont, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          icon: const Icon(Icons.add_rounded, size: 16),
          label: const Text('أضف للسلة'),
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
          return _WorkshopRankCard(
            rank: index + 1,
            workshop: workshops[index],
            onTap: () => onOpenWorkshop(workshops[index]),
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
    required this.onTap,
  });

  final int rank;
  final WorkshopDirectoryItem workshop;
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
            Text(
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
                  description: 'إذا لم تجد القطعة في الكتالوج، استخدم بطاقة «ما لقيت القطعة؟» لرفع طلب خاص وسنؤمّنها ونسعّرها لك.',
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
