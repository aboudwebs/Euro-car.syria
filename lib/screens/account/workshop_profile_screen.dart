import 'dart:typed_data';

import 'package:flutter/material.dart' hide Text;
import 'package:geolocator/geolocator.dart';

import '../../core/api_client.dart';
import '../../core/config.dart';
import '../../core/images.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../widgets/pickers.dart';
import '../../widgets/tx.dart';
import '../../widgets/verified_badges.dart';

class WorkshopProfileScreen extends StatefulWidget {
  const WorkshopProfileScreen({super.key});

  @override
  State<WorkshopProfileScreen> createState() => _WorkshopProfileScreenState();
}

class _WorkshopProfileScreenState extends State<WorkshopProfileScreen> {
  final _name = TextEditingController();
  final _city = TextEditingController();
  final _description = TextEditingController();
  final _whatsapp = TextEditingController();
  final _area = TextEditingController();
  final _address = TextEditingController();
  final _hours = TextEditingController();
  final Set<String> _specs = <String>{};
  List<_WorkshopPhoto> _photos = <_WorkshopPhoto>[];
  String? _avatarUrl;
  bool _avatarBusy = false;
  bool _loading = true;
  bool _saving = false;
  bool _photoBusy = false;
  bool _isListed = true;
  bool _isCommercialVerified = false;
  bool _isTopWorkshop = false;
  bool _listingBusy = false;
  String? _error;
  String? _notice;
  double? _latitude;
  double? _longitude;
  bool _locationBusy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    _description.dispose();
    _whatsapp.dispose();
    _area.dispose();
    _address.dispose();
    _hours.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await AppScope.read(context).api.getJson('/api/workshop/profile');
      final raw = data['profile'];
      if (raw is! Map) throw const ApiException('بيانات ملف الورشة غير صالحة.');
      _name.text = raw['name']?.toString() ?? '';
      _avatarUrl = raw['avatar_url']?.toString();
      _isListed = raw['is_listed'] != false;
      _isCommercialVerified = raw['is_commercial_verified'] == true ||
          raw['isCommercialVerified'] == true;
      _isTopWorkshop = raw['is_top_workshop'] == true ||
          raw['isTopWorkshop'] == true;
      _latitude = (raw['latitude'] as num?)?.toDouble();
      _longitude = (raw['longitude'] as num?)?.toDouble();
      _city.text = raw['city']?.toString() ?? '';
      _description.text = raw['description']?.toString() ?? '';
      _whatsapp.text = raw['whatsapp_phone']?.toString() ?? '';
      _area.text = raw['area']?.toString() ?? '';
      _address.text = raw['address']?.toString() ?? '';
      _hours.text = raw['working_hours']?.toString() ?? '';
      _specs
        ..clear()
        ..addAll(raw['specs'] is List ? (raw['specs'] as List).whereType<String>() : const <String>[]);
      _photos = raw['photos'] is List
          ? (raw['photos'] as List).whereType<Map>().map((e) => _WorkshopPhoto.fromJson(Map<String, dynamic>.from(e))).toList()
          : <_WorkshopPhoto>[];
      if (mounted) setState(() { _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    } catch (_) {
      if (mounted) setState(() { _error = 'تعذر تحميل بيانات الورشة.'; _loading = false; });
    }
  }

  Future<void> _setWorkshopLocation() async {
    if (_locationBusy) return;
    setState(() { _locationBusy = true; _error = null; });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const ApiException('فعّل خدمة الموقع GPS في الهاتف ثم حاول مجدداً.');
      }
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) throw const ApiException('لم يتم منح إذن الوصول إلى الموقع.');
      if (permission == LocationPermission.deniedForever) throw const ApiException('إذن الموقع مرفوض نهائياً. فعّله من إعدادات التطبيق.');
      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 25)),
      );
      if (!mounted) return;
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        _locationBusy = false;
        _notice = 'تم تحديد موقع الورشة. اضغط حفظ بيانات الورشة لتثبيته.';
      });
    } on ApiException catch (e) {
      if (mounted) setState(() { _locationBusy = false; _error = e.message; });
    } catch (_) {
      if (mounted) setState(() { _locationBusy = false; _error = 'تعذر تحديد الموقع. تحقق من GPS وحاول مجدداً.'; });
    }
  }

  void _clearWorkshopLocation() {
    setState(() {
      _latitude = null;
      _longitude = null;
      _notice = 'سيتم حذف موقع الورشة عند حفظ البيانات.';
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_name.text.trim().isEmpty || _city.text.trim().isEmpty) {
      showSnack(context, 'اسم الورشة والمحافظة مطلوبان.');
      return;
    }
    setState(() { _saving = true; _error = null; _notice = null; });
    try {
      await AppScope.read(context).api.putJson('/api/workshop/profile', <String, dynamic>{
        'name': _name.text.trim(),
        'city': _city.text.trim(),
        'description': _description.text.trim(),
        'whatsappPhone': _whatsapp.text.trim(),
        'area': _area.text.trim(),
        'address': _address.text.trim(),
        'workingHours': _hours.text.trim(),
        'specs': _specs.toList(),
        'latitude': _latitude,
        'longitude': _longitude,
      });
      if (mounted) setState(() { _saving = false; _notice = 'تم حفظ بيانات الورشة.'; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _saving = false; _error = e.message; });
    } catch (_) {
      if (mounted) setState(() { _saving = false; _error = 'تعذر حفظ بيانات الورشة.'; });
    }
  }

  Future<void> _setListingVisibility(bool isListed) async {
    if (_listingBusy || _isListed == isListed) return;
    if (!isListed) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('إزالة الورشة من الدليل؟'),
          content: const Text(
            'سيتم إخفاء الورشة من دليل ورشات الصيانة فقط. سيبقى الحساب وملف الورشة والصور محفوظة، ويمكنك إعادة تفعيل ظهورها لاحقاً.',
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('إزالة من الدليل'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }

    setState(() { _listingBusy = true; });
    try {
      final data = await AppScope.read(context).api.postJson(
        '/api/workshop/profile/listing',
        <String, dynamic>{'isListed': isListed},
      );
      if (mounted) {
        setState(() { _isListed = data['isListed'] == true; });
        showSnack(
          context,
          isListed
              ? 'تمت إعادة تفعيل ظهور الورشة في دليل الصيانة.'
              : 'تم إخفاء الورشة من دليل الصيانة، وبياناتها ما زالت محفوظة.',
        );
      }
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'تعذر تحديث ظهور الورشة.');
    } finally {
      if (mounted) setState(() { _listingBusy = false; });
    }
  }

  Future<void> _changeAvatar() async {
    if (_avatarBusy) return;
    setState(() { _avatarBusy = true; });
    try {
      final result = await pickPhoto(context, maxSide: 900, quality: 88);
      if (!mounted || result.bytes == null) {
        if (mounted && result.error != null) showSnack(context, result.error!);
        return;
      }
      final Uint8List bytes = result.bytes!;
      final String? ext = imageExtension(bytes);
      if (ext == null) {
        showSnack(context, 'صيغة الصورة غير مدعومة.');
        return;
      }
      final data = await AppScope.read(context).api.postMultipart(
        '/api/workshop/profile/avatar',
        fields: const <String, String>{},
        files: <UploadFile>[UploadFile(field: 'image', bytes: bytes, filename: 'workshop-avatar.$ext')],
      );
      if (mounted) {
        setState(() { _avatarUrl = data['avatarUrl']?.toString(); });
        showSnack(context, data['storageCleanupPending'] == true
            ? 'تم تغيير الصورة، وسيتم تنظيف الصورة القديمة لاحقاً.'
            : 'تم تحديث الصورة الرمزية للورشة.');
      }
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'تعذر تحديث الصورة الرمزية.');
    } finally {
      if (mounted) setState(() { _avatarBusy = false; });
    }
  }

  Future<void> _removeAvatar() async {
    if (_avatarBusy || _avatarUrl == null || _avatarUrl!.isEmpty) return;
    setState(() { _avatarBusy = true; });
    try {
      final data = await AppScope.read(context).api.deleteJson('/api/workshop/profile/avatar');
      if (mounted) {
        setState(() { _avatarUrl = null; });
        showSnack(context, data['storageCleanupPending'] == true
            ? 'تم حذف الصورة، لكن تنظيف ملف التخزين مؤجل.'
            : 'تم حذف الصورة الرمزية.');
      }
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'تعذر حذف الصورة الرمزية.');
    } finally {
      if (mounted) setState(() { _avatarBusy = false; });
    }
  }

  Future<void> _addPhoto() async {
    if (_photoBusy || _photos.length >= 8) return;
    setState(() { _photoBusy = true; });
    try {
      final result = await pickPhoto(context, maxSide: 1800, quality: 88);
      if (!mounted || result.bytes == null) {
        if (mounted && result.error != null) showSnack(context, result.error!);
        return;
      }
      final Uint8List bytes = result.bytes!;
      final String? ext = imageExtension(bytes);
      if (ext == null) {
        showSnack(context, 'صيغة الصورة غير مدعومة.');
        return;
      }
      final data = await AppScope.read(context).api.postMultipart(
        '/api/workshop/profile/photos',
        fields: const <String, String>{},
        files: <UploadFile>[UploadFile(field: 'image', bytes: bytes, filename: 'workshop.$ext')],
      );
      final raw = data['photo'];
      if (raw is Map && mounted) {
        setState(() { _photos.add(_WorkshopPhoto.fromJson(Map<String, dynamic>.from(raw))); });
      }
      if (mounted) showSnack(context, 'تم رفع صورة الورشة.');
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'تعذر رفع الصورة.');
    } finally {
      if (mounted) setState(() { _photoBusy = false; });
    }
  }

  Future<void> _setPrimary(_WorkshopPhoto photo) async {
    if (_photoBusy || photo.isPrimary) return;
    setState(() { _photoBusy = true; });
    try {
      await AppScope.read(context).api.putJson('/api/workshop/profile/photos', <String, dynamic>{'photoId': photo.id});
      if (mounted) {
        setState(() {
          _photos = _photos.map((p) => p.copyWith(isPrimary: p.id == photo.id)).toList();
        });
      }
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'تعذر تغيير الصورة الرئيسية.');
    } finally {
      if (mounted) setState(() { _photoBusy = false; });
    }
  }

  Future<void> _deletePhoto(_WorkshopPhoto photo) async {
    if (_photoBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الصورة'),
        content: const Text('هل تريد حذف هذه الصورة من ملف الورشة؟'),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (!mounted || confirmed != true || _photoBusy) return;
    setState(() { _photoBusy = true; });
    try {
      final data = await AppScope.read(context).api.deleteJson('/api/workshop/profile/photos?photoId=${Uri.encodeQueryComponent(photo.id)}');
      final primaryPhotoId = data['primaryPhotoId']?.toString();
      if (mounted) {
        setState(() {
          _photos = _photos
              .where((p) => p.id != photo.id)
              .map((p) => p.copyWith(isPrimary: p.id == primaryPhotoId))
              .toList();
        });
        if (data['storageCleanupPending'] == true) {
          showSnack(context, 'حُذفت الصورة، لكن تنظيف ملف التخزين مؤجل.');
        }
      }
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'تعذر حذف الصورة.');
    } finally {
      if (mounted) setState(() { _photoBusy = false; });
    }
  }

  Widget _field(String label, TextEditingController controller, {int lines = 1, String? hint}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        maxLines: lines,
        textDirection: TextDirection.rtl,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          alignLabelWithHint: lines > 1,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final AppState appState = AppScope.of(context);
    final String? userId = appState.user?.id;
    final bool showBlueBadge = _isCommercialVerified || (appState.user?.isCommercialVerified ?? false);
    final bool showGoldBadge = _isTopWorkshop || (userId != null && appState.topWorkshopIds.contains(userId));
    final String displayWorkshopName = _name.text.trim().isNotEmpty
        ? _name.text.trim()
        : (appState.user?.name.trim() ?? '');

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('ملف الورشة')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: <Widget>[
                  if (_error != null) _message(_error!, p.errText),
                  if (_notice != null) _message(_notice!, p.ok),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.line)),
                    child: Column(
                      children: <Widget>[
                        CircleAvatar(
                          radius: 46,
                          backgroundColor: p.primary.withValues(alpha: .10),
                          backgroundImage: _avatarUrl != null && _avatarUrl!.isNotEmpty ? NetworkImage(_avatarUrl!) : null,
                          child: _avatarUrl == null || _avatarUrl!.isEmpty
                              ? Icon(Icons.home_repair_service_rounded, color: p.primary, size: 38)
                              : null,
                        ),
                        const SizedBox(height: 10),
                        if (displayWorkshopName.isNotEmpty) ...<Widget>[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Flexible(
                                child: Text(
                                  displayWorkshopName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: p.text, fontSize: 17, fontWeight: FontWeight.w900),
                                ),
                              ),
                              if (showBlueBadge || showGoldBadge) ...<Widget>[
                                const SizedBox(width: 6),
                                WorkshopBadgesRow(
                                  isCommercialVerified: showBlueBadge,
                                  isTopWorkshop: showGoldBadge,
                                  size: 18,
                                  spacing: 4,
                                ),
                              ],
                            ],
                          ),
                          if (showBlueBadge || showGoldBadge) ...<Widget>[
                            const SizedBox(height: 8),
                            WorkshopBadgesRow(
                              isCommercialVerified: showBlueBadge,
                              isTopWorkshop: showGoldBadge,
                              size: 15,
                              showLabels: true,
                            ),
                          ],
                          const SizedBox(height: 8),
                        ],
                        Text('الصورة الرمزية للورشة', style: TextStyle(color: p.text, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text('تظهر بجانب اسم الورشة في دليل ورشات الصيانة.', style: TextStyle(color: p.muted, fontSize: 12), textAlign: TextAlign.center),
                        const SizedBox(height: 8),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 8,
                          children: <Widget>[
                            OutlinedButton.icon(
                              onPressed: _avatarBusy ? null : _changeAvatar,
                              icon: _avatarBusy
                                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.add_a_photo_outlined),
                              label: Text(_avatarUrl == null ? 'اختيار صورة' : 'تغيير الصورة'),
                            ),
                            if (_avatarUrl != null && _avatarUrl!.isNotEmpty)
                              TextButton.icon(
                                onPressed: _avatarBusy ? null : _removeAvatar,
                                icon: const Icon(Icons.delete_outline_rounded),
                                label: const Text('حذف'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _field('اسم الورشة *', _name),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: DropdownButtonFormField<String>(
                      initialValue: governorates.contains(_city.text) ? _city.text : null,
                      decoration: InputDecoration(
                        labelText: 'المحافظة *',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      items: governorates.map((city) => DropdownMenuItem<String>(value: city, child: Text(city))).toList(),
                      onChanged: (value) {
                        if (value != null) setState(() { _city.text = value; });
                      },
                    ),
                  ),
                  _field('المنطقة', _area),
                  _field('العنوان بالتفصيل', _address, lines: 2),
                  Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.line)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(children: <Widget>[
                          Icon(Icons.my_location_rounded, color: p.primary),
                          const SizedBox(width: 8),
                          Expanded(child: Text('موقع الورشة على GPS', style: TextStyle(color: p.text, fontWeight: FontWeight.w800))),
                        ]),
                        const SizedBox(height: 6),
                        Text(
                          _latitude != null && _longitude != null
                              ? 'تم تحديد الموقع. سيظهر للعملاء ضمن الورشات القريبة.'
                              : 'حدد موقع الورشة بدقة ليتمكن العملاء من العثور عليها بالقرب منهم.',
                          style: TextStyle(color: p.muted, fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, runSpacing: 8, children: <Widget>[
                          FilledButton.icon(
                            onPressed: _locationBusy ? null : _setWorkshopLocation,
                            icon: _locationBusy
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Icon(Icons.gps_fixed_rounded),
                            label: Text(_locationBusy ? 'جارٍ تحديد الموقع...' : _latitude == null ? 'تحديد موقعي' : 'تحديث الموقع'),
                          ),
                          if (_latitude != null && _longitude != null)
                            TextButton.icon(
                              onPressed: _clearWorkshopLocation,
                              icon: const Icon(Icons.delete_outline_rounded),
                              label: const Text('إزالة الموقع'),
                            ),
                        ]),
                        if (_latitude != null && _longitude != null)
                          Text(
                            'الإحداثيات: ${_latitude!.toStringAsFixed(5)}, ${_longitude!.toStringAsFixed(5)}',
                            textDirection: TextDirection.ltr,
                            style: TextStyle(color: p.muted, fontSize: 11),
                          ),
                      ],
                    ),
                  ),
                  _field('رقم واتساب الورشة', _whatsapp),
                  _field('ساعات العمل', _hours, hint: 'مثال: يومياً من 9 صباحاً حتى 6 مساءً'),
                  _field('نبذة عن الورشة', _description, lines: 4),
                  Text('اختصاصات الورشة', style: TextStyle(color: p.text, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: specialtyBrands.map((brand) => FilterChip(
                      label: Text(brand),
                      selected: _specs.contains(brand),
                      onSelected: (selected) => setState(() {
                        if (selected) { _specs.add(brand); } else { _specs.remove(brand); }
                      }),
                    )).toList(),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: <Widget>[
                      Expanded(child: Text('صور الورشة (${_photos.length}/8)', style: TextStyle(color: p.text, fontWeight: FontWeight.w800))),
                      TextButton.icon(
                        onPressed: _photos.length >= 8 || _photoBusy ? null : _addPhoto,
                        icon: _photoBusy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('إضافة صورة'),
                      ),
                    ],
                  ),
                  Text('اضغط على الصورة لتعيينها رئيسية، ويمكنك حذف الصور غير المناسبة.', style: TextStyle(color: p.muted, fontSize: 12)),
                  const SizedBox(height: 10),
                  if (_photos.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: p.line)),
                      child: Text('لم تضف صوراً للورشة بعد.', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _photos.length,
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10),
                      itemBuilder: (context, index) {
                        final photo = _photos[index];
                        return InkWell(
                          onTap: _photoBusy ? null : () => _setPrimary(photo),
                          borderRadius: BorderRadius.circular(14),
                          child: Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.network(photo.url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => ColoredBox(color: p.panel, child: const Icon(Icons.broken_image_outlined)))),
                              if (photo.isPrimary)
                                PositionedDirectional(start: 6, top: 6, child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(20)), child: const Text('رئيسية', style: TextStyle(color: Colors.white, fontSize: 11)))),
                              PositionedDirectional(end: 4, top: 4, child: IconButton.filledTonal(onPressed: _photoBusy ? null : () => _deletePhoto(photo), icon: const Icon(Icons.delete_outline_rounded, size: 18))),
                            ],
                          ),
                        );
                      },
                    ),
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: p.panel,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: p.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(
                              _isListed ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                              color: _isListed ? p.ok : p.muted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _isListed ? 'الورشة ظاهرة في دليل الصيانة' : 'الورشة مخفية من دليل الصيانة',
                                style: TextStyle(color: p.text, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'يمكنك إخفاء الورشة مؤقتاً دون حذف حسابك أو بياناتك وصورك، ثم إعادة تفعيل ظهورها متى أردت.',
                          style: TextStyle(color: p.muted, fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        if (_isListed)
                          OutlinedButton.icon(
                            onPressed: _listingBusy ? null : () => _setListingVisibility(false),
                            style: OutlinedButton.styleFrom(foregroundColor: p.errText),
                            icon: _listingBusy
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.visibility_off_outlined),
                            label: const Text('إزالة الورشة من دليل ورشات الصيانة'),
                          )
                        else
                          FilledButton.icon(
                            onPressed: _listingBusy ? null : () => _setListingVisibility(true),
                            icon: _listingBusy
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Icon(Icons.visibility_outlined),
                            label: const Text('إعادة تفعيل ظهور الورشة'),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.save_outlined),
                      label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ بيانات الورشة'),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _message(String value, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(value, style: TextStyle(color: color), textAlign: TextAlign.center),
  );
}

class _WorkshopPhoto {
  const _WorkshopPhoto({required this.id, required this.url, required this.isPrimary});
  factory _WorkshopPhoto.fromJson(Map<String, dynamic> json) => _WorkshopPhoto(
    id: json['id']?.toString() ?? '',
    url: json['url']?.toString() ?? '',
    isPrimary: json['isPrimary'] == true,
  );
  final String id;
  final String url;
  final bool isPrimary;
  _WorkshopPhoto copyWith({bool? isPrimary}) => _WorkshopPhoto(id: id, url: url, isPrimary: isPrimary ?? this.isPrimary);
}
