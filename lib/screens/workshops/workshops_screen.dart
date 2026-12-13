import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';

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

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final AppState state = AppScope.read(context);
      final Map<String, dynamic> data = await state.api.getJson('/api/workshops', auth: false);
      final Object? raw = data['workshops'];
      final List<WorkshopDirectoryItem> items = raw is List
          ? raw.whereType<Map<String, dynamic>>().map(WorkshopDirectoryItem.fromJson).where((w) => w.name.isNotEmpty && w.phone.isNotEmpty).toList()
          : <WorkshopDirectoryItem>[];
      if (mounted) setState(() { _workshops = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    } catch (_) {
      if (mounted) setState(() { _error = 'تعذر تحميل الورشات. تحقق من الاتصال وحاول مجدداً.'; _loading = false; });
    }
  }

  List<WorkshopDirectoryItem> get _filtered {
    final String q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _workshops;
    return _workshops.where((w) => '${w.name} ${w.city} ${w.specs.join(' ')}'.toLowerCase().contains(q)).toList();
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

  void _openDetails(WorkshopDirectoryItem workshop) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => WorkshopDetailsScreen(
        workshop: workshop,
        onCall: () => _openPhone(workshop.phone),
        onWhatsApp: () => _openWhatsApp(workshop.whatsappPhone),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final List<WorkshopDirectoryItem> shown = _filtered;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('ورشات الصيانة')),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('اعثر على ورشة وتواصل معها مباشرة', style: TextStyle(color: p.muted, fontSize: 13)),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    textDirection: TextDirection.rtl,
                    decoration: InputDecoration(
                      hintText: 'ابحث بالاسم أو المحافظة أو الاختصاص',
                      prefixIcon: const Icon(Icons.search_rounded),
                      filled: true,
                      fillColor: p.panel,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.line)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: p.line)),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                color: p.primary,
                child: _loading
                    ? ListView(physics: const AlwaysScrollableScrollPhysics(), children: const <Widget>[SizedBox(height: 150), Center(child: CircularProgressIndicator())])
                    : _error != null
                        ? ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(20), children: <Widget>[
                            const SizedBox(height: 80),
                            Icon(Icons.wifi_off_rounded, size: 42, color: p.muted),
                            const SizedBox(height: 12),
                            Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.text)),
                            const SizedBox(height: 12),
                            Center(child: TextButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة'))),
                          ])
                        : shown.isEmpty
                            ? ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(24), children: <Widget>[
                                const SizedBox(height: 80),
                                Icon(Icons.storefront_outlined, size: 46, color: p.muted),
                                const SizedBox(height: 12),
                                Text(_workshops.isEmpty ? 'لا توجد ورشات معتمدة حالياً' : 'لا توجد نتائج مطابقة', textAlign: TextAlign.center, style: TextStyle(color: p.text, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 6),
                                Text('اسحب للأسفل للتحديث', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                              ])
                            : ListView.separated(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                                itemCount: shown.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 10),
                                itemBuilder: (context, index) => WorkshopDirectoryItemCard(
                                  workshop: shown[index],
                                  onCall: () => _openPhone(shown[index].phone),
                                  onWhatsApp: () => _openWhatsApp(shown[index].whatsappPhone),
                                  onDetails: () => _openDetails(shown[index]),
                                ),
                              ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WorkshopDirectoryItem {
  const WorkshopDirectoryItem({
    required this.id, required this.name, required this.phone, required this.whatsappPhone, required this.avatarUrl,
    required this.city, required this.specs, required this.description, required this.area,
    required this.address, required this.workingHours, required this.photos,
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
    photos: json['photos'] is List
        ? (json['photos'] as List).whereType<Map>().map((e) => e['url']?.toString() ?? '').where((e) => e.isNotEmpty).toList()
        : const <String>[],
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
}

class WorkshopDirectoryItemCard extends StatelessWidget {
  const WorkshopDirectoryItemCard({super.key, required this.workshop, required this.onCall, required this.onWhatsApp, required this.onDetails});

  final WorkshopDirectoryItem workshop;
  final VoidCallback onCall;
  final VoidCallback onWhatsApp;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.line)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (workshop.photos.isNotEmpty) ...<Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SizedBox(
                height: 150,
                width: double.infinity,
                child: Image.network(workshop.photos.first, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => ColoredBox(color: p.primary.withValues(alpha: .08), child: const Icon(Icons.home_repair_service_outlined))),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: <Widget>[
              CircleAvatar(
                radius: 25,
                backgroundColor: p.primary.withValues(alpha: .12),
                backgroundImage: workshop.avatarUrl != null && workshop.avatarUrl!.isNotEmpty ? NetworkImage(workshop.avatarUrl!) : null,
                child: workshop.avatarUrl == null || workshop.avatarUrl!.isEmpty
                    ? Icon(Icons.home_repair_service_rounded, color: p.primary)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(workshop.name, style: TextStyle(color: p.text, fontSize: 16, fontWeight: FontWeight.w900)),
                if (workshop.city.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Row(children: <Widget>[Icon(Icons.location_on_outlined, size: 15, color: p.muted), const SizedBox(width: 3), Text(workshop.city, style: TextStyle(color: p.muted, fontSize: 12))])),
              ])),
            ],
          ),
          if (workshop.description.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 10), child: Text(workshop.description, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 12))),
          if (workshop.address.isNotEmpty || workshop.area.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 7), child: Row(children: <Widget>[
              Icon(Icons.place_outlined, size: 15, color: p.muted),
              const SizedBox(width: 4),
              Expanded(child: Text([workshop.area, workshop.address].where((s) => s.trim().isNotEmpty).join(' - '), style: TextStyle(color: p.muted, fontSize: 12))),
            ])),
          if (workshop.workingHours.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: <Widget>[
              Icon(Icons.schedule_rounded, size: 15, color: p.muted),
              const SizedBox(width: 4),
              Expanded(child: Text(workshop.workingHours, style: TextStyle(color: p.muted, fontSize: 12))),
            ])),
          if (workshop.photos.length > 1)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text('+ ${workshop.photos.length - 1} صور إضافية', style: TextStyle(color: p.muted, fontSize: 11))),
          if (workshop.specs.isNotEmpty) Padding(
            padding: const EdgeInsets.only(top: 13),
            child: Wrap(spacing: 6, runSpacing: 6, children: workshop.specs.map((s) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: p.primary.withValues(alpha: .08), borderRadius: BorderRadius.circular(20)),
              child: Text(s, style: TextStyle(color: p.text, fontSize: 11, fontWeight: FontWeight.w600)),
            )).toList()),
          ),
          const SizedBox(height: 14),
          Row(children: <Widget>[
            Expanded(child: OutlinedButton.icon(onPressed: onCall, icon: const Icon(Icons.call_outlined, size: 17), label: const Text('اتصال'))),
            const SizedBox(width: 8),
            Expanded(child: FilledButton.icon(onPressed: onWhatsApp, icon: const Icon(Icons.chat_rounded, size: 17), label: const Text('واتساب'))),
          ]),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: onDetails,
              icon: const Icon(Icons.arrow_forward_rounded, size: 17),
              label: const Text('تفاصيل الورشة'),
            ),
          ),
        ],
      ),
    );
  }
}

class WorkshopDetailsScreen extends StatelessWidget {
  const WorkshopDetailsScreen({
    super.key,
    required this.workshop,
    required this.onCall,
    required this.onWhatsApp,
  });

  final WorkshopDirectoryItem workshop;
  final VoidCallback onCall;
  final VoidCallback onWhatsApp;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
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
                    backgroundImage: workshop.avatarUrl != null && workshop.avatarUrl!.isNotEmpty ? NetworkImage(workshop.avatarUrl!) : null,
                    child: workshop.avatarUrl == null || workshop.avatarUrl!.isEmpty
                        ? Icon(Icons.home_repair_service_rounded, color: p.primary, size: 30)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(workshop.name, style: TextStyle(color: p.text, fontSize: 23, fontWeight: FontWeight.w900))),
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
