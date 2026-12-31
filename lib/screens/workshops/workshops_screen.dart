import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/i18n.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../widgets/feedback.dart';
import '../../widgets/verified_badges.dart';
import '../home/tab_header.dart';

class WorkshopsScreen extends StatefulWidget {
  const WorkshopsScreen({super.key});

  @override
  State<WorkshopsScreen> createState() => WorkshopDirectoryItemsScreenState();
}

class WorkshopDirectoryItemsScreenState extends State<WorkshopsScreen> {
  final TextEditingController _search = TextEditingController();
  List<WorkshopDirectoryItem> _workshops = const <WorkshopDirectoryItem>[];
  bool _loading = true;
  String? _error;
  Position? _myPosition;
  bool _locationBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool force = false}) async {
    if (mounted) setState(() { _loading = true; _error = null; });
    final AppState state = AppScope.read(context);
    try {
      // Reuse the shared AppState result instead of fetching the same public directory again.
      // Concurrent callers are coalesced by AppState.loadWorkshops().
      if (force || !state.workshopsLoaded) {
        await state.loadWorkshops();
      }
      if (!mounted) return;
      setState(() {
        _workshops = state.workshops;
        _error = state.workshopsError;
        _loading = !state.workshopsLoaded && state.workshopsLoading;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is ApiException
            ? error.message
            : 'تعذر تحميل الورشات. تحقق من الاتصال وحاول مجدداً.';
        _loading = false;
      });
    }
  }

  Future<void> _findNearby() async {
    if (_locationBusy) return;
    setState(() { _locationBusy = true; });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw const ApiException('فعّل خدمة GPS في الهاتف لعرض الورشات القريبة.');
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) throw const ApiException('لم يتم منح إذن الوصول إلى الموقع.');
      if (permission == LocationPermission.deniedForever) throw const ApiException('إذن الموقع مرفوض نهائياً. فعّله من إعدادات التطبيق.');
      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 25)),
      );
      if (mounted) setState(() { _myPosition = position; _locationBusy = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() { _locationBusy = false; }); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    } catch (_) {
      if (mounted) { setState(() { _locationBusy = false; }); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تحديد موقعك. تحقق من GPS وحاول مجدداً.'))); }
    }
  }
  List<WorkshopDirectoryItem> get _filtered {
    final String q = _search.text.trim().toLowerCase();
    final items = q.isEmpty ? _workshops.toList() : _workshops.where((w) => '${w.name} ${w.city} ${w.specs.join(' ')}'.toLowerCase().contains(q)).toList();
    final origin = _myPosition;
    if (origin != null) {
      items.sort((a, b) {
        final da = a.distanceFrom(origin);
        final db = b.distanceFrom(origin);
        if (da == null) return db == null ? 0 : 1;
        if (db == null) return -1;
        return da.compareTo(db);
      });
    }
    return items;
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

  void _openDetails(WorkshopDirectoryItem workshop, {bool isTopWorkshop = false}) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => WorkshopDetailsScreen(
        workshop: workshop,
        isTopWorkshop: isTopWorkshop || workshop.isTopWorkshop,
        onCall: () => _openPhone(workshop.phone),
        onWhatsApp: () => _openWhatsApp(workshop.whatsappPhone),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final List<WorkshopDirectoryItem> shown = _filtered;
    final Set<String> topIds = computeTopWorkshopIds(_workshops);
    return Column(
      children: <Widget>[
        const TabHeader(
          title: 'ورشات الصيانة',
          subtitle: 'اعثر على ورشة وتواصل معها مباشرة',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _locationBusy
                      ? null
                      : (_myPosition == null ? _findNearby : () => setState(() { _myPosition = null; })),
                  icon: _locationBusy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(_myPosition == null ? Icons.my_location_rounded : Icons.location_disabled_outlined),
                  label: Text(
                    tr(_locationBusy
                        ? 'جارٍ تحديد موقعك...'
                        : _myPosition == null
                            ? 'اعرض الورشات الأقرب إليّ'
                            : 'إلغاء ترتيب الأقرب'),
                  ),
                ),
              ),
              if (_myPosition != null)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    tr('تم ترتيب الورشات حسب المسافة من موقعك.'),
                    style: TextStyle(color: p.muted, fontSize: 11),
                  ),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                textDirection: TextDirection.rtl,
                decoration: InputDecoration(
                  hintText: tr('ابحث بالاسم أو المحافظة أو الاختصاص'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: p.panel,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: p.line),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: p.line),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _load(force: true),
            color: p.primary,
            backgroundColor: p.panel,
            child: _loading
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const <Widget>[
                      Padding(
                        padding: EdgeInsets.fromLTRB(16, 8, 16, 24),
                        child: LoadingBlock(message: 'جارٍ تحميل دليل الورشات...'),
                      ),
                    ],
                  )
                : _error != null
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(20),
                        children: <Widget>[
                          const SizedBox(height: 80),
                          Icon(Icons.wifi_off_rounded, size: 42, color: p.muted),
                          const SizedBox(height: 12),
                          Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.text)),
                          const SizedBox(height: 12),
                          Center(
                            child: TextButton.icon(
                              onPressed: _load,
                              icon: const Icon(Icons.refresh),
                              label: Text(tr('إعادة المحاولة')),
                            ),
                          ),
                        ],
                      )
                    : shown.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(24),
                            children: <Widget>[
                              const SizedBox(height: 80),
                              Icon(Icons.storefront_outlined, size: 46, color: p.muted),
                              const SizedBox(height: 12),
                              Text(
                                tr(_workshops.isEmpty ? 'لا توجد ورشات معتمدة حالياً' : 'لا توجد نتائج مطابقة'),
                                textAlign: TextAlign.center,
                                style: TextStyle(color: p.text, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                tr('اسحب للأسفل للتحديث'),
                                textAlign: TextAlign.center,
                                style: TextStyle(color: p.muted),
                              ),
                            ],
                          )
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 104),
                            itemCount: shown.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final WorkshopDirectoryItem workshop = shown[index];
                              final bool isTop = workshop.isTopWorkshop || topIds.contains(workshop.id);
                              return WorkshopDirectoryItemCard(
                                workshop: workshop,
                                isTopWorkshop: isTop,
                                onDetails: () => _openDetails(workshop, isTopWorkshop: isTop),
                                origin: _myPosition,
                              );
                            },
                          ),
          ),
        ),
      ],
    );
  }
}

class WorkshopDirectoryItem {
  const WorkshopDirectoryItem({
    required this.id, required this.name, required this.phone, required this.whatsappPhone, required this.avatarUrl,
    required this.city, required this.specs, required this.description, required this.area,
    required this.address, required this.workingHours, required this.photos,
    this.latitude, this.longitude,
    this.completedOrdersCount = 0,
    this.pulledPartsCount = 0,
    this.isCommercialVerified = false,
    this.isTopWorkshop = false,
  });

  factory WorkshopDirectoryItem.fromJson(Map<String, dynamic> json) => WorkshopDirectoryItem(
    id: json['id']?.toString() ?? '',
    name: json['name']?.toString().trim() ?? '',
    phone: json['phone']?.toString().trim() ?? '',
    whatsappPhone: json['whatsappPhone']?.toString().trim().isNotEmpty == true
        ? json['whatsappPhone'].toString().trim() : (json['phone']?.toString().trim() ?? ''),
    avatarUrl: json['avatarUrl']?.toString(),
    city: json['city']?.toString().trim() ?? '',
    specs: json['specs'] is List ? (json['specs'] as List).whereType<String>().toList() : const <String>[],
    description: json['description']?.toString() ?? '',
    area: json['area']?.toString() ?? '',
    address: json['address']?.toString() ?? '',
    workingHours: json['workingHours']?.toString() ?? '',
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
    photos: json['photos'] is List
        ? (json['photos'] as List).whereType<Map>().map((e) => e['url']?.toString() ?? '').where((e) => e.isNotEmpty).toList()
        : const <String>[],
    completedOrdersCount: (json['completedOrdersCount'] as num?)?.toInt() ??
        (json['completed_orders_count'] as num?)?.toInt() ??
        (json['ordersCount'] as num?)?.toInt() ??
        0,
    pulledPartsCount: (json['pulledPartsCount'] as num?)?.toInt() ??
        (json['pulled_parts_count'] as num?)?.toInt() ??
        (json['totalPulledParts'] as num?)?.toInt() ??
        0,
    isCommercialVerified: json['isCommercialVerified'] == true ||
        json['is_commercial_verified'] == true ||
        json['isVerified'] == true ||
        json['is_verified'] == true,
    isTopWorkshop: json['isTopWorkshop'] == true ||
        json['is_top_workshop'] == true,
  );

  final String id;
  final String name;
  final String phone;
  final String whatsappPhone;
  final String? avatarUrl;
  final String city;
  final List<String> specs;
  final String description;
  final String area;
  final String address;
  final String workingHours;
  final List<String> photos;
  final double? latitude;
  final double? longitude;
  final int completedOrdersCount;
  final int pulledPartsCount;
  final bool isCommercialVerified;
  final bool isTopWorkshop;

  double? distanceFrom(Position origin) {
    if (latitude == null || longitude == null) return null;
    return Geolocator.distanceBetween(origin.latitude, origin.longitude, latitude!, longitude!);
  }
}

/// Automatically selects up to 5 workshops with the highest pulled parts / completed orders.
Set<String> computeTopWorkshopIds(Iterable<WorkshopDirectoryItem> workshops) {
  final List<WorkshopDirectoryItem> ranked = workshops
      .where((WorkshopDirectoryItem w) => w.pulledPartsCount > 0 || w.completedOrdersCount > 0)
      .toList()
    ..sort((WorkshopDirectoryItem a, WorkshopDirectoryItem b) {
      final int byParts = b.pulledPartsCount.compareTo(a.pulledPartsCount);
      if (byParts != 0) return byParts;
      return b.completedOrdersCount.compareTo(a.completedOrdersCount);
    });
  return ranked.take(5).map((WorkshopDirectoryItem w) => w.id).where((String id) => id.isNotEmpty).toSet();
}

class WorkshopDirectoryItemCard extends StatelessWidget {
  const WorkshopDirectoryItemCard({
    super.key,
    required this.workshop,
    required this.onDetails,
    this.origin,
    this.isTopWorkshop = false,
  });

  final WorkshopDirectoryItem workshop;
  final VoidCallback onDetails;
  final Position? origin;
  final bool isTopWorkshop;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final bool showTopBadge = isTopWorkshop || workshop.isTopWorkshop;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: p.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.line),
      ),
      child: Row(
        children: <Widget>[
          CircleAvatar(
            radius: 23,
            backgroundColor: p.primary.withValues(alpha: .12),
            backgroundImage: workshop.avatarUrl != null && workshop.avatarUrl!.isNotEmpty
                ? ResizeImage(NetworkImage(workshop.avatarUrl!), width: 138, height: 138)
                : null,
            child: workshop.avatarUrl == null || workshop.avatarUrl!.isEmpty
                ? Icon(Icons.home_repair_service_rounded, color: p.primary, size: 22)
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        workshop.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.text, fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (workshop.isCommercialVerified || showTopBadge) ...<Widget>[
                      const SizedBox(width: 5),
                      WorkshopBadgesRow(
                        isCommercialVerified: workshop.isCommercialVerified,
                        isTopWorkshop: showTopBadge,
                        size: 16,
                        spacing: 3,
                      ),
                    ],
                  ],
                ),
                if (origin != null && workshop.distanceFrom(origin!) != null) ...<Widget>[
                  const SizedBox(height: 3),
                  Row(children: <Widget>[
                    Icon(Icons.near_me_outlined, size: 13, color: p.primary),
                    const SizedBox(width: 3),
                    Text(_formatDistance(workshop.distanceFrom(origin!)!), style: TextStyle(color: p.primary, fontSize: 11, fontWeight: FontWeight.w700)),
                  ]),
                ],
                if (workshop.city.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 3),
                  Row(
                    children: <Widget>[
                      Icon(Icons.location_on_outlined, size: 13, color: p.muted),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          workshop.city,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: p.muted, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          TextButton(
            onPressed: onDetails,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('تفاصيل الورشة', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

String _formatDistance(double meters) => meters < 1000 ? '${meters.round()} متر' : '${(meters / 1000).toStringAsFixed(1)} كم';

class WorkshopDetailsScreen extends StatelessWidget {
  const WorkshopDetailsScreen({
    super.key,
    required this.workshop,
    required this.onCall,
    required this.onWhatsApp,
    this.isTopWorkshop = false,
  });

  final WorkshopDirectoryItem workshop;
  final VoidCallback onCall;
  final VoidCallback onWhatsApp;
  final bool isTopWorkshop;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final bool showTopBadge = isTopWorkshop || workshop.isTopWorkshop;
    final String location = <String>[workshop.city, workshop.area, workshop.address]
        .where((value) => value.trim().isNotEmpty).join(' - ');
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('تفاصيل الورشة')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (workshop.photos.isNotEmpty) ...<Widget>[
                SizedBox(
                  height: 220,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: workshop.photos.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, index) => ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: AspectRatio(
                        aspectRatio: 1.25,
                        child: Image.network(
                          workshop.photos[index],
                          fit: BoxFit.cover,
                          cacheWidth: (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context))
                              .round()
                              .clamp(320, 1600),
                          errorBuilder: (_, __, ___) => ColoredBox(
                            color: p.panel,
                            child: Icon(Icons.home_repair_service_outlined, color: p.muted, size: 42),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ] else ...<Widget>[
                Container(
                  height: 150,
                  width: double.infinity,
                  decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(18)),
                  child: Icon(Icons.home_repair_service_outlined, color: p.primary, size: 54),
                ),
                const SizedBox(height: 20),
              ],
              Row(
                children: <Widget>[
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: p.primary.withValues(alpha: .12),
                    backgroundImage: workshop.avatarUrl != null && workshop.avatarUrl!.isNotEmpty
                      ? ResizeImage(NetworkImage(workshop.avatarUrl!), width: 138, height: 138)
                      : null,
                    child: workshop.avatarUrl == null || workshop.avatarUrl!.isEmpty
                        ? Icon(Icons.home_repair_service_rounded, color: p.primary, size: 30)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            workshop.name,
                            style: TextStyle(color: p.text, fontSize: 23, fontWeight: FontWeight.w900),
                          ),
                        ),
                        if (workshop.isCommercialVerified || showTopBadge) ...<Widget>[
                          const SizedBox(width: 7),
                          WorkshopBadgesRow(
                            isCommercialVerified: workshop.isCommercialVerified,
                            isTopWorkshop: showTopBadge,
                            size: 20,
                            spacing: 4,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (workshop.city.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Row(children: <Widget>[
                    Icon(Icons.location_on_outlined, color: p.muted, size: 17),
                    const SizedBox(width: 5),
                    Text(workshop.city, style: TextStyle(color: p.muted, fontSize: 14)),
                  ]),
                ),
              if (workshop.specs.isNotEmpty) ...<Widget>[
                const SizedBox(height: 18),
                Text('الاختصاصات', style: TextStyle(color: p.text, fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: workshop.specs.map((spec) => Chip(
                    label: Text(spec),
                    backgroundColor: p.primary.withValues(alpha: .08),
                    side: BorderSide(color: p.line),
                  )).toList(),
                ),
              ],
              if (workshop.description.trim().isNotEmpty)
                _DetailSection(title: 'نبذة عن الورشة', icon: Icons.info_outline_rounded, child: Text(workshop.description, style: TextStyle(color: p.muted, height: 1.7))),
              if (location.isNotEmpty)
                _DetailSection(title: 'العنوان', icon: Icons.place_outlined, child: Text(location, style: TextStyle(color: p.muted, height: 1.6))),
              if (workshop.workingHours.trim().isNotEmpty)
                _DetailSection(title: 'ساعات العمل', icon: Icons.schedule_rounded, child: Text(workshop.workingHours, style: TextStyle(color: p.muted))),
              _DetailSection(title: 'رقم الهاتف', icon: Icons.call_outlined, child: Text(workshop.phone, textDirection: TextDirection.ltr, style: TextStyle(color: p.text, fontWeight: FontWeight.w600))),
              const SizedBox(height: 20),
              Row(children: <Widget>[
                Expanded(child: OutlinedButton.icon(onPressed: onCall, icon: const Icon(Icons.call_outlined), label: const Text('اتصال'))),
                const SizedBox(width: 10),
                Expanded(child: FilledButton.icon(onPressed: onWhatsApp, icon: const Icon(Icons.chat_rounded), label: const Text('واتساب'))),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.title, required this.icon, required this.child});

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.line)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(children: <Widget>[
              Icon(icon, size: 18, color: p.primary),
              const SizedBox(width: 8),
              Text(title, style: TextStyle(color: p.text, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}
