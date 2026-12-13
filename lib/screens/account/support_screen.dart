import 'package:flutter/material.dart' hide Text;

import '../../core/api_client.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../widgets/pickers.dart';
import '../../widgets/tx.dart';

const Map<String, String> _ticketCategories = <String, String>{
  'orders': 'الطلبات',
  'account': 'الحساب وتسجيل الدخول',
  'payment': 'الدفع والفواتير',
  'workshop': 'الورشات والدليل',
  'technical': 'مشكلة تقنية',
  'other': 'موضوع آخر',
};

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final _subject = TextEditingController();
  final _message = TextEditingController();
  List<_Ticket> _tickets = <_Ticket>[];
  String _category = 'technical';
  String? _whatsapp;
  String _whatsappMessage = 'أريد التواصل مع دعم اليورو';
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final api = AppScope.read(context).api;
      final ticketData = await api.getJson('/api/support/tickets');
      Map<String, dynamic> configData = <String, dynamic>{};
      try {
        configData = await api.getJson('/api/support/config', auth: false);
      } catch (_) {
        // WhatsApp is optional; ticket support must remain available if contact settings are unavailable.
      }
      final rawTickets = ticketData['tickets'];
      if (!mounted) return;
      setState(() {
        _tickets = rawTickets is List
            ? rawTickets.whereType<Map>().map((e) => _Ticket.fromJson(Map<String, dynamic>.from(e))).toList()
            : <_Ticket>[];
        _whatsapp = configData['whatsappPhone']?.toString();
        _whatsappMessage = configData['message']?.toString() ?? _whatsappMessage;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    } catch (_) {
      if (mounted) setState(() { _error = 'تعذر تحميل مركز الدعم.'; _loading = false; });
    }
  }

  Future<void> _sendTicket() async {
    if (_sending) return;
    if (_subject.text.trim().length < 3 || _message.text.trim().length < 10) {
      showSnack(context, 'أدخل عنواناً واضحاً ووصفاً لا يقل عن 10 أحرف.');
      return;
    }
    setState(() { _sending = true; _error = null; });
    try {
      await AppScope.read(context).api.postJson('/api/support/tickets', <String, dynamic>{
        'category': _category,
        'subject': _subject.text.trim(),
        'message': _message.text.trim(),
      });
      _subject.clear();
      _message.clear();
      await _load();
      if (mounted) showSnack(context, 'تم إرسال طلب الدعم. يمكنك متابعة حالته من هذه الصفحة.');
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'تعذر إرسال الطلب.');
    } finally {
      if (mounted) setState(() { _sending = false; });
    }
  }

  Future<void> _openWhatsApp() async {
    final phone = (_whatsapp ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (phone.length < 8) {
      showSnack(context, 'التواصل عبر واتساب غير متاح حالياً. أرسل طلب دعم من النموذج.');
      return;
    }
    final url = 'https://wa.me/$phone?text=${Uri.encodeComponent(_whatsappMessage)}';
    if (!await openExternalUrl(url) && mounted) showSnack(context, 'تعذر فتح واتساب.');
  }

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('مركز الدعم الفني')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                children: <Widget>[
                  if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(_error!, style: TextStyle(color: p.errText), textAlign: TextAlign.center)),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: p.panel,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: p.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(children: <Widget>[
                          Icon(Icons.support_agent_rounded, color: p.primary, size: 28),
                          const SizedBox(width: 10),
                          Expanded(child: Text('نحن هنا لمساعدتك', style: TextStyle(color: p.text, fontSize: 17, fontWeight: FontWeight.w800))),
                        ]),
                        const SizedBox(height: 7),
                        Text('اختر الحل السريع أو أرسل طلباً وسنتابع المشكلة معك.', style: TextStyle(color: p.muted, fontSize: 13)),
                        const SizedBox(height: 14),
                        SizedBox(width: double.infinity, child: OutlinedButton.icon(
                          onPressed: _openWhatsApp,
                          icon: const Icon(Icons.chat_rounded),
                          label: const Text('تواصل مع الدعم عبر واتساب'),
                        )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('المساعدة السريعة', style: TextStyle(color: p.text, fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  const _FaqItem(question: 'لا أستطيع تسجيل الدخول', answer: 'تأكد من إدخال رقم الهاتف وكلمة المرور بشكل صحيح. إذا نسيت كلمة المرور، استخدم خيار «نسيت كلمة المرور» في شاشة الدخول.'),
                  const _FaqItem(question: 'لم يظهر طلبي أو لم تتحدث حالته', answer: 'افتح قسم «طلباتي» واسحب الشاشة للأسفل للتحديث. إذا بقيت المشكلة، أرسل طلب دعم مع رقم الطلب إن وجد.'),
                  const _FaqItem(question: 'كيف أضيف أو أعدّل بيانات الورشة؟', answer: 'من «حسابي» افتح «ملف الورشة» وعدّل البيانات والاختصاصات وأضف صور الورشة، ثم اضغط حفظ.'),
                  const _FaqItem(question: 'كيف أتابع الدين أو الرصيد؟', answer: 'افتح «لوحتي» في حساب الورشة لمراجعة الرصيد والحركات والمدة المتبقية للدين.'),
                  const SizedBox(height: 20),
                  Text('إرسال طلب دعم', style: TextStyle(color: p.text, fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.line)),
                    child: Column(
                      children: <Widget>[
                        DropdownButtonFormField<String>(
                          initialValue: _category,
                          decoration: const InputDecoration(labelText: 'تصنيف المشكلة', border: OutlineInputBorder()),
                          items: _ticketCategories.entries.map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value))).toList(),
                          onChanged: (value) { if (value != null) setState(() { _category = value; }); },
                        ),
                        const SizedBox(height: 12),
                        TextField(controller: _subject, textDirection: TextDirection.rtl, decoration: const InputDecoration(labelText: 'عنوان المشكلة', border: OutlineInputBorder())),
                        const SizedBox(height: 12),
                        TextField(controller: _message, minLines: 4, maxLines: 7, textDirection: TextDirection.rtl, decoration: const InputDecoration(labelText: 'اشرح المشكلة بالتفصيل', alignLabelWithHint: true, border: OutlineInputBorder())),
                        const SizedBox(height: 12),
                        SizedBox(width: double.infinity, height: 48, child: FilledButton.icon(
                          onPressed: _sending ? null : _sendTicket,
                          icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send_rounded),
                          label: Text(_sending ? 'جارٍ الإرسال...' : 'إرسال الطلب'),
                        )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(children: <Widget>[
                    Expanded(child: Text('طلباتي السابقة', style: TextStyle(color: p.text, fontSize: 16, fontWeight: FontWeight.w800))),
                    Text('${_tickets.length}', style: TextStyle(color: p.muted, fontSize: 12)),
                  ]),
                  const SizedBox(height: 8),
                  if (_tickets.isEmpty)
                    Padding(padding: const EdgeInsets.all(18), child: Text('لا توجد طلبات دعم حتى الآن.', textAlign: TextAlign.center, style: TextStyle(color: p.muted)))
                  else
                    ..._tickets.map((ticket) => _TicketCard(ticket: ticket)),
                ],
              ),
            ),
    );
  }
}

class _FaqItem extends StatelessWidget {
  const _FaqItem({required this.question, required this.answer});
  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      title: Text(question, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      children: <Widget>[Align(alignment: Alignment.centerRight, child: Text(answer, textAlign: TextAlign.right))],
    ),
  );
}

class _Ticket {
  const _Ticket({required this.id, required this.category, required this.subject, required this.message, required this.status, this.reply});
  factory _Ticket.fromJson(Map<String, dynamic> json) => _Ticket(
    id: json['id']?.toString() ?? '',
    category: json['category']?.toString() ?? 'other',
    subject: json['subject']?.toString() ?? '',
    message: json['message']?.toString() ?? '',
    status: json['status']?.toString() ?? 'open',
    reply: json['admin_reply']?.toString(),
  );
  final String id;
  final String category;
  final String subject;
  final String message;
  final String status;
  final String? reply;
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({required this.ticket});
  final _Ticket ticket;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final String status = switch (ticket.status) {
      'in_progress' => 'قيد المعالجة',
      'answered' => 'تم الرد',
      'closed' => 'مغلق',
      _ => 'مفتوح',
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.panel, borderRadius: BorderRadius.circular(15), border: Border.all(color: p.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
        Row(children: <Widget>[
          Expanded(child: Text(ticket.subject, style: TextStyle(color: p.text, fontWeight: FontWeight.w800))),
          Text(status, style: TextStyle(color: ticket.status == 'answered' ? p.ok : p.muted, fontSize: 11)),
        ]),
        const SizedBox(height: 5),
        Text('${_ticketCategories[ticket.category] ?? 'موضوع آخر'} • ${ticket.message}', maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: 12)),
        if (ticket.reply != null && ticket.reply!.trim().isNotEmpty) ...<Widget>[
          const Divider(height: 18),
          Text('رد الدعم: ${ticket.reply}', style: TextStyle(color: p.text, fontSize: 12)),
        ],
      ]),
    );
  }
}
