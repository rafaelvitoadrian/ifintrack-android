import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import '../service/access_store.dart';
import '../service/ai_chat_service.dart';
import '../service/api.dart';
import '../service/api_error.dart';
import '../service/session_store.dart';
import '../store/app_store.dart';
import '../widgets/ai_activity.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';

const suggestions = [
  'Berapa total pengeluaran saya di semua rekening?',
  'Bandingkan pengeluaran bulan ini dengan bulan lalu.',
  'Di mana saya bisa berhemat?',
  'Buat akun keuangan baru bernama Kas Harian.',
  'Catat pengeluaran makan 25000 hari ini.'
];

class AiMessage {
  final String role, text;
  final AiActivity? activity;
  final bool error;
  Map<String, dynamic>? action;
  String actionStatus = 'pending';
  String? actionResult;
  final String? retryQuestion;
  final String requestId = DateTime.now().microsecondsSinceEpoch.toString();
  AiMessage(this.role, this.text,
      {this.activity, this.error = false, this.action, this.retryQuestion});
}

class AiScreen extends StatefulWidget {
  final AiChatService? service;
  const AiScreen({super.key, this.service});
  @override
  State<AiScreen> createState() => _AiScreenState();
}

class _AiScreenState extends State<AiScreen> {
  static String _savedScope = '';
  static String _consentedScope = '';
  static final List<AiMessage> _saved = [];
  static final List<Map<String, String>> _savedHistory = [];
  late final AiChatService _service;
  final _question = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, String>> get _history => _savedHistory;
  Map<String, dynamic>? _status;
  String? _statusError;
  bool _busy = false, _executing = false;
  bool _diagnostics = false;
  bool _consentOpen = false;
  int _turn = 0;
  AiActivity? _activity;
  String get _scope =>
      '${SessionStore.instance.host}\n${SessionStore.instance.token}\n${SessionStore.instance.aiHost}';
  late String _boundScope;
  List<AiMessage> get _messages => _saved;
  bool get _pending =>
      _messages.any((m) => m.action != null && m.actionStatus == 'pending');
  bool get _enabled =>
      _status?['enabled'] == true &&
      (_status?['active'] is! Map || _status!['active']['ready'] == true) &&
      AccessStore.instance.can('ai', 'initiate');
  @override
  void initState() {
    super.initState();
    _service = widget.service ?? AiChatService();
    _boundScope = _scope;
    if (_savedScope != _scope) {
      _consentedScope = '';
      _saved.clear();
      _savedHistory.clear();
      _savedScope = _scope;
    }
    SessionStore.instance.addListener(_sessionChanged);
    _diagnostics = AccessStore.instance.can('log');
    AccessStore.instance.addListener(_accessChanged);
    _loadStatus();
  }

  void _accessChanged() {
    final allowed = AccessStore.instance.can('log');
    if (_diagnostics == allowed || !mounted) return;
    _diagnostics = allowed;
    // Drop previously rendered diagnostic transcripts on permission revocation.
    if (!allowed) {
      _saved.clear();
      _savedHistory.clear();
      _service.cancel();
    }
    setState(() {});
  }

  void _sessionChanged() {
    if (_scope == _boundScope) return;
    _consentedScope = '';
    _service.cancel();
    _turn++;
    _activity?.finish('cancelled');
    _activity = null;
    if (mounted)
      setState(() {
        _messages.clear();
        _history.clear();
        _busy = false;
        _status = null;
        _boundScope = _scope;
        _savedScope = _scope;
      });
  }

  @override
  void dispose() {
    SessionStore.instance.removeListener(_sessionChanged);
    AccessStore.instance.removeListener(_accessChanged);
    _service.cancel();
    if (_busy && !_executing) _activity?.finish('cancelled');
    _question.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    if (SessionStore.instance.aiHost.trim().isEmpty) {
      if (mounted)
        setState(() {
          _status = null;
          _statusError =
              'Atur alamat gateway AI di Pengaturan untuk mengaktifkan chatbot.';
        });
      return;
    }
    final scope = _scope;
    if (mounted) setState(() => _statusError = null);
    try {
      final res = await api.aiConfig();
      if (!mounted || scope != _scope) return;
      if (res.data is! Map) throw StateError('Invalid config');
      setState(() => _status = Map<String, dynamic>.from(res.data as Map));
    } catch (_) {
      if (mounted && scope == _scope)
        setState(() => _statusError =
            'Gateway AI belum dapat dihubungi. Periksa koneksi lalu coba lagi.');
    }
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients)
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
    });
  }

  Future<bool> _confirmAiContext() async {
    final scope = _scope;
    if (_consentedScope == scope) return true;
    if (_consentOpen) return false;
    _consentOpen = true;
    final active =
        _status?['active'] is Map ? _status!['active'] as Map : const {};
    final provider = '${active['label'] ?? 'layanan AI'}';
    final providerHost =
        Uri.tryParse('${active['endpoint'] ?? ''}')?.host ?? '';
    final gatewayHost = Uri.tryParse(SessionStore.instance.aiHost)?.host ?? '';
    bool? accepted;
    try {
      accepted = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (sheetContext) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Izinkan analisis keuangan dengan AI?',
                    style: Theme.of(sheetContext).textTheme.titleLarge),
                const SizedBox(height: 16),
                const Text(
                    'Saat Anda mengirim pesan, aplikasi membaca rekening, kategori, dan transaksi milik akun yang sedang login. Ringkasan data keuangan, sampel transaksi, pesan, serta riwayat percakapan dikirim melalui gateway ke penyedia AI untuk membuat jawaban.'),
                const SizedBox(height: 12),
                Text(
                    'Penyedia AI: $provider${providerHost.isEmpty ? '' : ' ($providerHost)'}.'),
                if (gatewayHost.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Gateway yang Anda gunakan: $gatewayHost.'),
                ],
                const SizedBox(height: 12),
                const Text(
                    'Password dan token login backend tidak dikirim ke penyedia AI. Gateway memakai token login untuk membaca data dari backend. Tindakan membuat atau mengubah data tetap memerlukan persetujuan Anda.'),
                const SizedBox(height: 12),
                const Text(
                    'Anda dapat membatalkan dan tetap memakai fitur pencatatan keuangan. Persetujuan berlaku untuk sesi dan gateway ini selama aplikasi berjalan.'),
                const SizedBox(height: 20),
                FilledButton(
                    onPressed: () => Navigator.pop(sheetContext, true),
                    child: const Text('Izinkan & lanjutkan')),
                const SizedBox(height: 8),
                OutlinedButton(
                    onPressed: () => Navigator.pop(sheetContext, false),
                    child: const Text('Batal')),
              ]),
        ),
      );
    } finally {
      _consentOpen = false;
    }
    if (!mounted || scope != _scope || accepted != true) return false;
    _consentedScope = scope;
    return true;
  }

  Future<void> _ask([String? preset]) async {
    final q = (preset ?? _question.text).trim();
    if (q.isEmpty || _busy || _pending || !_enabled) return;
    if (q.length > 2000) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pesan maksimal 2.000 karakter.')));
      return;
    }
    if (!await _confirmAiContext() || !mounted || !_enabled || _busy) return;
    final scope = _scope,
        turn = ++_turn,
        activity = AiActivity()
          ..step('request', 'Menyiapkan permintaan',
              'Menyiapkan konteks percakapan dan memeriksa akses.');
    setState(() {
      _busy = true;
      _activity = activity;
      _messages.add(AiMessage('user', q));
      if (_messages.length > 80)
        _messages.removeRange(0, _messages.length - 80);
      _question.clear();
    });
    _scrollDown();
    try {
      final data = await _service.ask(q, List.of(_history),
          onActivity: (key, label, detail) {
        if (mounted && turn == _turn && scope == _scope)
          activity.step(key, label, detail);
      });
      if (!mounted || turn != _turn || scope != _scope) return;
      activity.step('response', 'Memeriksa respons AI');
      Map<String, dynamic>? preview;
      if (data['actions'] is List && (data['actions'] as List).isNotEmpty) {
        activity.step('preview', 'Memvalidasi usulan',
            'Membaca data terbaru dan menyiapkan rincian persetujuan.');
        final action =
            Map<String, dynamic>.from((data['actions'] as List).first as Map);
        preview = await _service.prepare(
            {'tool': action['tool'], 'arguments': action['arguments']});
      }
      if (!mounted || turn != _turn || scope != _scope) return;
      final partial = data['stats'] is Map &&
          data['stats']['partial'] == true &&
          data['stats']['contextOnly'] != true;
      activity.finish(
          preview != null
              ? 'waiting'
              : partial
                  ? 'partial'
                  : 'done',
          model: data['model']?.toString());
      final answer =
          '${data['answer']}${partial ? '\n\n**Data sebagian:** ringkasan belum mencakup seluruh riwayat rekening.' : ''}';
      setState(() => _messages.add(
          AiMessage('assistant', answer, activity: activity, action: preview)));
      _history.addAll([
        {'role': 'user', 'content': q},
        {
          'role': 'assistant',
          'content':
              '$answer${preview == null ? '' : '\n[Usulan belum dijalankan] ${preview['tool']}'}'
        }
      ]);
      if (_history.length > 40) _history.removeRange(0, _history.length - 40);
    } on AiCancelled {
      if (mounted && turn == _turn && scope == _scope) {
        activity.finish('cancelled');
        setState(() => _messages.add(AiMessage(
            'assistant', 'Permintaan dihentikan.',
            activity: activity, error: true, retryQuestion: q)));
      }
    } catch (error) {
      if (!mounted || turn != _turn || scope != _scope) return;
      activity.finish('failed');
      setState(() => _messages.add(AiMessage(
          'assistant',
          error is ApiError
              ? error.message
              : 'Permintaan belum selesai. Periksa koneksi dan coba kembali.',
          activity: activity,
          error: true,
          retryQuestion: q)));
    } finally {
      if (mounted && turn == _turn && scope == _scope) {
        setState(() {
          _busy = false;
          _activity = null;
        });
        _scrollDown();
      }
    }
  }

  Future<void> _execute(AiMessage message) async {
    if (_busy || message.actionStatus != 'pending') return;
    final scope = _scope;
    setState(() {
      _busy = true;
      _executing = true;
      message.actionStatus = 'executing';
    });
    try {
      final result = await _service.execute(message.action!, message.requestId);
      if (!mounted || scope != _scope) return;
      setState(() {
        message.actionStatus = 'done';
        message.actionResult =
            '${result['message'] ?? 'Perubahan berhasil disimpan.'}';
      });
      _history.add({
        'role': 'assistant',
        'content': '[Hasil tool terverifikasi] ${message.actionResult}'
      });
      message.activity?.finish('done');
      AppStore.instance.refresh();
    } catch (_) {
      if (mounted && scope == _scope)
        setState(() {
          message.actionStatus = 'unconfirmed';
          message.actionResult =
              'Hasil belum terkonfirmasi. Periksa data sebelum mengulang agar tidak terjadi duplikasi.';
        });
    } finally {
      if (mounted && scope == _scope)
        setState(() {
          _busy = false;
          _executing = false;
        });
    }
  }

  void _deny(AiMessage message) {
    setState(() => message.actionStatus = 'denied');
    message.activity?.finish('cancelled');
    _history.add({
      'role': 'user',
      'content':
          '[Keputusan pengguna] Usulan ${message.action?['tool']} ditolak. Jangan jalankan.'
    });
  }

  Future<void> _clear() async {
    if (_busy) return;
    final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Mulai percakapan baru?'),
                content: const Text(
                    'Riwayat chat dan usulan yang belum dijalankan akan dibersihkan.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Batal')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Mulai baru'))
                ]));
    if (ok == true && mounted)
      setState(() {
        _messages.clear();
        _history.clear();
      });
  }

  @override
  Widget build(BuildContext context) {
    final active =
        _status?['active'] is Map ? _status!['active'] as Map : const {};
    return PopScope(
        canPop: !_executing,
        child: Scaffold(
            appBar: AppBar(title: const Text('Tanya AI'), actions: [
              IconButton(
                  tooltip: 'Percakapan baru',
                  onPressed: _busy ? null : _clear,
                  icon: const Icon(Icons.edit_square)),
              IconButton(
                  tooltip: 'Periksa koneksi AI',
                  onPressed: _busy ? null : _loadStatus,
                  icon: const Icon(Icons.refresh_rounded))
            ]),
            body: Column(children: [
              Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(children: [
                    const IfinMark(size: 30),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(
                            AccessStore.instance.can('log')
                                ? 'Semua rekening · ${active['model'] ?? 'AI'}'
                                : 'Asisten keuangan · Semua rekening',
                            style: Theme.of(context).textTheme.bodySmall)),
                    Icon(
                        _enabled
                            ? Icons.check_circle_rounded
                            : Icons.cloud_off_rounded,
                        size: 18,
                        color: _enabled
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.error)
                  ])),
              if (_statusError != null || (_status != null && !_enabled))
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Callout(
                        tone: 'warn',
                        text: _statusError ??
                            'Chat belum tersedia untuk konfigurasi atau izin sesi ini.')),
              Expanded(
                  child: ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                      itemCount: _messages.isEmpty
                          ? 1
                          : _messages.length + (_activity != null ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (_messages.isEmpty)
                          return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 20),
                                Text('Ada yang ingin kamu kelola?',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall),
                                const SizedBox(height: 10),
                                Text(
                                    'Analisis semua rekening, cari pola pengeluaran, atau siapkan perubahan dengan persetujuanmu.',
                                    style:
                                        Theme.of(context).textTheme.bodyMedium),
                                const SizedBox(height: 20),
                                for (final suggestion in suggestions)
                                  Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: OutlinedButton(
                                          onPressed: _enabled && !_busy
                                              ? () => _ask(suggestion)
                                              : null,
                                          style: OutlinedButton.styleFrom(
                                              alignment: Alignment.centerLeft,
                                              padding:
                                                  const EdgeInsets.all(14)),
                                          child: Text(suggestion)))
                              ]);
                        if (index < _messages.length)
                          return _bubble(_messages[index]);
                        return AiActivityButton(activity: _activity!);
                      })),
              if (_pending)
                const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Text(
                        'Tinjau dan setujui atau tolak usulan sebelum melanjutkan chat.')),
              SafeArea(
                  top: false,
                  child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                                child: TextField(
                                    controller: _question,
                                    minLines: 1,
                                    maxLines: 5,
                                    enabled: !_busy && !_pending && _enabled,
                                    decoration: const InputDecoration(
                                        hintText:
                                            'Tanya atau kelola keuangan…'),
                                    onSubmitted: (_) => _ask())),
                            const SizedBox(width: 8),
                            if (_busy && !_executing)
                              IconButton.filled(
                                  tooltip: 'Hentikan respons',
                                  onPressed: _service.cancel,
                                  icon: const Icon(Icons.stop_rounded))
                            else
                              IconButton.filled(
                                  tooltip: 'Kirim pesan',
                                  onPressed: _busy || _pending || !_enabled
                                      ? null
                                      : () => _ask(),
                                  icon: const Icon(Icons.arrow_upward_rounded))
                          ]))),
            ])));
  }

  Widget _bubble(AiMessage message) {
    final mine = message.role == 'user';
    final visibleText = visibleAiText(message.text,
        diagnostics: AccessStore.instance.can('log'));
    return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
            crossAxisAlignment:
                mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (message.activity != null)
                AiActivityButton(activity: message.activity!),
              Container(
                  width: mine ? null : double.infinity,
                  margin: EdgeInsets.only(left: mine ? 30 : 0),
                  padding: EdgeInsets.all(mine ? 16 : 4),
                  decoration: BoxDecoration(
                      color: mine
                          ? Theme.of(context).colorScheme.primaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(22)),
                  child: MarkdownBody(
                      data: visibleText,
                      selectable: true,
                      shrinkWrap: true,
                      onTapLink: (_, __, ___) {})),
              if (!mine)
                Wrap(spacing: 4, children: [
                  IconButton(
                      tooltip: 'Salin jawaban',
                      onPressed: () =>
                          Clipboard.setData(ClipboardData(text: visibleText)),
                      icon: const Icon(Icons.copy_rounded, size: 17)),
                  if (message.retryQuestion != null)
                    TextButton.icon(
                        onPressed: _busy || _pending
                            ? null
                            : () => _ask(message.retryQuestion),
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Coba kembali'))
                ]),
              if (message.action != null) _approval(message),
            ]));
  }

  Widget _approval(AiMessage message) {
    final diagnostics = AccessStore.instance.can('log');
    String visible(Object? value) =>
        visibleAiText(value, diagnostics: diagnostics);
    final preview = message.action!,
        entries =
            preview['entries'] is List ? preview['entries'] as List : const [];
    return AppCard(
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(visible(preview['title'] ?? 'Usulan perubahan'),
          style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 6),
      Text(visible(preview['scopeLabel']),
          style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 12),
      for (final entry in entries)
        if (entry is List &&
            entry.length >= 2 &&
            (diagnostics || visibleAiEntryLabel(entry[0])))
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(visible(entry[0]),
                        style: Theme.of(context).textTheme.labelSmall),
                    SelectableText(visible(entry[1]))
                  ])),
      if (message.actionStatus == 'pending') ...[
        const Text('Belum disimpan. Periksa rincian sebelum menyetujui.'),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton(
              onPressed: _busy ? null : () => _execute(message),
              child: const Text('Setujui & simpan')),
          OutlinedButton(
              onPressed: _busy ? null : () => _deny(message),
              child: const Text('Tolak'))
        ])
      ] else
        Text(visible(message.actionStatus == 'done'
            ? message.actionResult ?? 'Tersimpan'
            : message.actionStatus == 'executing'
                ? 'Menyimpan perubahan…'
                : message.actionStatus == 'denied'
                    ? 'Usulan ditolak. Tidak ada perubahan disimpan.'
                    : message.actionResult ?? 'Belum terkonfirmasi.')),
    ]));
  }
}
