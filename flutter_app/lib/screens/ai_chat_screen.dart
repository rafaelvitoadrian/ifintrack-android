import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import '../service/access_store.dart';
import '../service/ai_chat_service.dart';
import '../service/api_error.dart';
import '../service/chat_media.dart';
import '../service/session_store.dart';
import '../store/app_store.dart';
import '../widgets/ai_activity.dart';
import '../widgets/brand.dart';
import '../widgets/chat_theme.dart';

const suggestions = [
  'Berapa pengeluaran bulan lalu?',
  'Tampilkan 10 transaksi bulan ini.',
  'Kategori apa yang paling banyak saya belanjakan bulan lalu?',
];

class AiScreen extends StatefulWidget {
  final AiChatService? service;
  final ChatMedia? media;
  const AiScreen({super.key, this.service, this.media});
  @override
  State<AiScreen> createState() => _AiScreenState();
}

class _AiScreenState extends State<AiScreen> {
  static String _consentedScope = '';
  late final AiChatService _service;
  late final ChatMedia _media;
  final _question = TextEditingController();
  final _scroll = ScrollController();
  final _inputFocus = FocusNode();
  List<Map<String, dynamic>> _threads = [];
  List<AgentMessage> _messages = [];
  final Map<String, Map<String, dynamic>> _actions = {};
  final Set<String> _autoAttempted = {}, _continued = {};
  String? _threadId, _error, _uploadStatus;
  String _title = 'Percakapan baru',
      _mode = 'ask',
      _turnMode = 'ask',
      _language = 'id-ID';
  bool _loading = true,
      _busy = false,
      _saving = false,
      _enabled = false,
      _latest = false;
  bool _fileSupported = false,
      _voiceSupported = false,
      _listening = false,
      _consentOpen = false;
  bool _uploadCancelled = false;
  int _revision = 0;
  late String _boundScope;
  AgentMessage? _streaming;
  AiActivity? _activity;
  Timer? _paintTimer;
  Map<String, dynamic>? _attachment;
  String get _scope => _service.scope;
  bool get _locked =>
      _loading || _busy || _saving || _uploadStatus != null || _listening;
  bool get _can => AccessStore.instance.can('ai', 'initiate');
  bool get _compactInput =>
      MediaQuery.sizeOf(context).height -
          MediaQuery.viewInsetsOf(context).bottom <
      260;
  String get _selectionKey =>
      'akun.agent.thread.${base64Url.encode(utf8.encode('${SessionStore.instance.host}\n${SessionStore.instance.identity}\n${SessionStore.instance.aiHost}'))}';

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? AiChatService();
    _media = widget.media ?? ChatMedia();
    _boundScope = _scope;
    _scroll.addListener(_onScroll);
    _question.addListener(_draftChanged);
    SessionStore.instance.addListener(_sessionChanged);
    AccessStore.instance.addListener(_accessChanged);
    _bootstrap();
    _media.capabilities().then((value) {
      if (mounted)
        setState(() {
          _fileSupported = value['files'] == true;
          _voiceSupported = value['speech'] == true;
        });
    }).catchError((Object _) {});
  }

  void _draftChanged() {
    if (mounted) setState(() {});
  }

  void _sessionChanged() {
    if (_boundScope == _scope) return;
    _reset();
    _boundScope = _scope;
    _bootstrap();
  }

  void _accessChanged() {
    if (!_can) {
      _reset();
      if (mounted)
        setState(() {
          _enabled = false;
          _loading = false;
          _error = 'Profil izin tidak mengizinkan chat.';
        });
    } else if (!_enabled && !_loading) {
      _bootstrap();
    } else if (mounted) {
      setState(() {});
    }
  }

  void _reset() {
    _service.cancel();
    _revision++;
    _paintTimer?.cancel();
    _activity?.finish('cancelled');
    _activity = null;
    _messages = [];
    _threads = [];
    _actions.clear();
    _autoAttempted.clear();
    _continued.clear();
    _threadId = null;
    _attachment = null;
    _streaming = null;
    _error = null;
    _uploadStatus = null;
    _busy = false;
    _saving = false;
    _listening = false;
    _question.clear();
  }

  @override
  void dispose() {
    SessionStore.instance.removeListener(_sessionChanged);
    AccessStore.instance.removeListener(_accessChanged);
    _discardDraft();
    _service.cancel();
    _paintTimer?.cancel();
    _scroll.dispose();
    _question.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  bool _current(int rev, String scope) =>
      mounted && rev == _revision && scope == _scope && _can;
  String _friendly(Object error) => visibleAiText(
      error is ApiError
          ? error.message
          : error is PlatformException
              ? error.message ?? 'File belum dapat dibaca.'
              : 'Asisten belum dapat dihubungi. Periksa koneksi lalu coba lagi.',
      diagnostics: AccessStore.instance.can('log'));
  Future<void> _bootstrap() async {
    final scope = _scope, rev = ++_revision;
    if (mounted)
      setState(() {
        _loading = true;
        _error = null;
      });
    try {
      if (!_can)
        throw ApiError('Profil izin tidak mengizinkan chat.', status: 403);
      final config = await _service.config();
      if (!_current(rev, scope)) return;
      _enabled = config['enabled'] == true;
      if (!_enabled) throw ApiError('Asisten belum diaktifkan oleh pengelola.');
      if (_consentedScope == scope) {
        await _load();
        return;
      }
    } catch (error) {
      if (mounted && rev == _revision && scope == _scope)
        _error = _friendly(error);
    }
    if (mounted && rev == _revision)
      setState(() {
        _loading = false;
      });
  }

  Future<bool> _consent() async {
    if (_consentedScope == _scope) return true;
    if (_consentOpen || !_can) return false;
    _consentOpen = true;
    final scope = _scope;
    final accepted = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (context) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Izinkan analisis keuangan dengan AI?',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 16),
                  const Text(
                      'Pesan, riwayat chat, lampiran yang Anda pilih, serta data rekening, kategori, dan transaksi yang diperlukan diproses oleh agent-service dan penyedia AI untuk menjawab pertanyaan Anda.'),
                  const SizedBox(height: 12),
                  Text(
                      'Layanan chat: ${Uri.tryParse(SessionStore.instance.aiHost)?.host ?? ''}'),
                  const SizedBox(height: 12),
                  const Text(
                      'Agent-service memakai token sesi untuk membaca backend. Password dan token login tidak diberikan kepada model AI. Riwayat disimpan di server dan dapat Anda hapus lewat menu chat.'),
                  const SizedBox(height: 12),
                  const Text(
                      'Mode awal meminta persetujuan sebelum perubahan disimpan. Anda dapat mengatur mode persetujuan untuk setiap chat.'),
                  const SizedBox(height: 20),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Izinkan & lanjutkan')),
                  const SizedBox(height: 8),
                  OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Batal')),
                ])));
    _consentOpen = false;
    if (!mounted || scope != _scope || accepted != true || !_can) return false;
    _consentedScope = scope;
    return true;
  }

  Future<void> _load({bool fresh = false, String? selected}) async {
    if (!_enabled || !_can || !await _consent() || !mounted) return;
    _service.cancel();
    final scope = _scope, rev = ++_revision;
    _discardDraft();
    setState(() {
      _loading = true;
      _error = null;
      _attachment = null;
    });
    try {
      final threads = await _service.threads();
      final saved =
          (await SessionStore.instance.storage.readAll())[_selectionKey];
      if (!_current(rev, scope)) return;
      final id = selected ??
          (fresh
              ? null
              : threads.any((t) => t['id'] == saved)
                  ? saved
                  : threads.firstOrNull?['id'] as String?);
      final details = id == null
          ? await _service.createThread()
          : await _service.thread(id);
      if (!_current(rev, scope)) return;
      final nextId = id ?? details['threadId'];
      if (!isAgentId(nextId))
        throw ApiError('Percakapan baru belum tersedia. Coba muat ulang.');
      final raw = details['messages'] ?? [];
      if (raw is! List || raw.length > 80 || raw.any((m) => m is! Map))
        throw ApiError('Riwayat chat belum dapat dibaca.');
      final messages = raw
          .whereType<Map>()
          .where((v) => ['user', 'assistant'].contains(v['role']))
          .map(AgentMessage.fromJson)
          .toList();
      _threadId = nextId as String;
      _title = '${details['title'] ?? 'Percakapan baru'}';
      _mode = validApprovalMode(details['approvalMode']);
      _messages = messages;
      _streaming = null;
      _actions.clear();
      _autoAttempted.clear();
      _continued.clear();
      _threads = threads.any((t) => t['id'] == nextId)
          ? threads
          : [
              {'id': nextId, 'title': _title, 'approvalMode': _mode},
              ...threads
            ].take(20).toList();
      await SessionStore.instance.storage.write(_selectionKey, nextId);
      if (!_current(rev, scope)) return;
      _jump();
      unawaited(_checkProposals());
    } catch (error) {
      if (_current(rev, scope)) _error = _friendly(error);
    } finally {
      if (_current(rev, scope))
        setState(() {
          _loading = false;
        });
    }
  }

  void _discardDraft() {
    final id = _attachment?['id'], thread = _threadId;
    if (id is String && thread != null && _consentedScope == _scope) {
      unawaited(
          _service.discardAttachment(thread, id).catchError((Object _) {}));
    }
  }

  void _onScroll() {
    final latest = _scroll.hasClients &&
        _scroll.position.maxScrollExtent - _scroll.offset > 100;
    if (latest != _latest && mounted)
      setState(() {
        _latest = latest;
      });
  }

  void _jump({bool force = true}) {
    if (!force && _latest) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients)
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send({bool retry = false, String? continuation}) async {
    if (_locked || !_enabled || !_can) return;
    if (_threadId == null) {
      await _load();
      if (_threadId == null || !mounted) return;
    }
    final text = _question.text.trim().isEmpty && _attachment != null
        ? 'Jelaskan isi lampiran ini.'
        : _question.text.trim();
    AgentMessage? user;
    if (retry || continuation != null) {
      for (final message in _messages.reversed) {
        if (message.role == 'user') {
          user = message;
          break;
        }
      }
    } else if (text.isNotEmpty && text.length <= 2000) {
      user = AgentMessage(
          id: newMessageId(),
          role: 'user',
          parts: [
            {'type': 'text', 'text': text}
          ],
          metadata: _attachment == null
              ? {}
              : {'attachment': Map<String, dynamic>.from(_attachment!)});
    }
    if (user == null) return;
    final rev = ++_revision, scope = _scope;
    _turnMode = _mode;
    if (retry) {
      while (_messages.isNotEmpty && _messages.last.role == 'assistant') {
        _messages.removeLast();
      }
    }
    if (!retry && continuation == null) {
      _messages.add(user);
      if (_messages.length > 80)
        _messages.removeRange(0, _messages.length - 80);
      _question.clear();
      _attachment = null;
    }
    _streaming = null;
    _activity = AiActivity()..step('connect', 'Mengirim pertanyaan…');
    setState(() {
      _busy = true;
      _error = null;
    });
    _jump();
    try {
      final answer = await _service.stream(_threadId!, user,
          regenerate: retry,
          continuationProposalId: continuation, onUpdate: (state) {
        if (!_current(rev, scope)) return;
        _streaming = state.message;
        _activity?.step(state.phase, state.phase);
        _paintTimer ??= Timer(const Duration(milliseconds: 50), () {
          _paintTimer = null;
          if (_current(rev, scope)) {
            setState(() {});
            _jump(force: false);
          }
        });
      });
      if (!_current(rev, scope)) return;
      _messages.add(answer);
      if (_messages.length > 80)
        _messages.removeRange(0, _messages.length - 80);
      _streaming = null;
      _activity?.finish('done');
      unawaited(_checkProposals(automatic: true, mode: _turnMode));
    } on AiCancelled {
      if (_current(rev, scope))
        _error =
            'Proses dihentikan. Muat ulang riwayat untuk melihat pesan yang tersimpan.';
    } catch (error) {
      if (_current(rev, scope)) _error = _friendly(error);
    } finally {
      _paintTimer?.cancel();
      _paintTimer = null;
      if (_current(rev, scope)) {
        _activity?.finish(_error == null ? 'done' : 'error');
        setState(() {
          _busy = false;
        });
        _jump(force: false);
      }
    }
  }

  void _stop() {
    _service.cancel();
    _revision++;
    _paintTimer?.cancel();
    _paintTimer = null;
    _activity?.finish('cancelled');
    if (_streaming != null && _streaming!.text.isNotEmpty)
      _messages.add(_streaming!);
    setState(() {
      _busy = false;
      _streaming = null;
      _error =
          'Proses dihentikan. Muat ulang riwayat untuk memeriksa pesan yang tersimpan.';
    });
  }

  Future<void> _checkProposals(
      {bool automatic = false, String mode = 'ask'}) async {
    if (_threadId == null || _messages.isEmpty) return;
    final scope = _scope, thread = _threadId;
    final revision = _revision, message = _messages.last.id;
    for (final proposal in _messages.last.proposals) {
      final id = proposal['proposalId'] as String;
      try {
        final result = await _service.action(thread!, proposal);
        if (!mounted ||
            scope != _scope ||
            thread != _threadId ||
            revision != _revision ||
            _messages.lastOrNull?.id != message) return;
        setState(() {
          _actions[id] = result;
        });
        if (automatic &&
            result['status'] == 'pending' &&
            !_autoAttempted.contains(id) &&
            mayAutoApprove(mode, proposal['tool']) &&
            mayAutoApprove(_mode, proposal['tool'])) {
          _autoAttempted.add(id);
          // Finish rendering the turn before starting a server-approved action.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                scope == _scope &&
                thread == _threadId &&
                revision == _revision &&
                _messages.lastOrNull?.id == message)
              _decide(proposal, 'approve', automatic: true);
          });
        } else if (result['status'] == 'applied' &&
            result['continuationStarted'] != true) {
          _continue(id);
        }
      } catch (error) {
        if (mounted && scope == _scope && thread == _threadId)
          setState(() {
            _actions[id] = {'error': _friendly(error)};
          });
      }
    }
  }

  void _continue(String id) {
    if (_locked || _continued.contains(id)) return;
    _continued.add(id);
    unawaited(_send(continuation: id));
  }

  Future<void> _decide(Map<String, dynamic> proposal, String decision,
      {bool automatic = false}) async {
    if (_locked ||
        _threadId == null ||
        _actions[proposal['proposalId']]?['status'] != 'pending') return;
    final scope = _scope,
        thread = _threadId!,
        id = proposal['proposalId'] as String;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await _service.action(thread, proposal,
          decision: decision, automatic: automatic);
      if (!mounted || scope != _scope || thread != _threadId) return;
      setState(() {
        _actions[id] = result;
      });
      if (result['status'] == 'applied') AppStore.instance.invalidate();
    } catch (error) {
      if (mounted && scope == _scope && thread == _threadId)
        setState(() {
          _actions[id] = {'error': _friendly(error)};
        });
    } finally {
      if (mounted && scope == _scope && thread == _threadId) {
        setState(() {
          _saving = false;
        });
        if (_actions[id]?['status'] == 'applied' &&
            _actions[id]?['continuationStarted'] != true) _continue(id);
      }
    }
  }

  Future<void> _changeMode(String mode) async {
    if (_locked || _threadId == null || mode == _mode) return;
    final scope = _scope, thread = _threadId;
    if (mode != 'ask') {
      final accepted = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  scrollable: true,
                  title: Text(approvalLabels[mode]!),
                  content: Text(
                      '${approvalDescriptions[mode]} Berlaku untuk usulan baru di chat ini. Izin akun tetap berlaku.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Batal')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Gunakan mode'))
                  ]));
      if (accepted != true ||
          !mounted ||
          scope != _scope ||
          thread != _threadId) return;
    }
    await _update({'approvalMode': mode});
  }

  Future<void> _update(Map<String, dynamic> values) async {
    if (_locked || _threadId == null) return;
    final scope = _scope, thread = _threadId;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await _service.updateThread(thread!, values);
      if (!mounted || scope != _scope || thread != _threadId) return;
      setState(() {
        if (result['title'] is String) _title = result['title'];
        _mode = validApprovalMode(result['approvalMode'] ?? _mode);
      });
    } catch (error) {
      if (mounted && scope == _scope)
        setState(() {
          _error = _friendly(error);
        });
    } finally {
      if (mounted && scope == _scope)
        setState(() {
          _saving = false;
        });
    }
  }

  Future<void> _rename() async {
    final scope = _scope, thread = _threadId;
    final visibleTitle =
        visibleAiText(_title, diagnostics: AccessStore.instance.can('log'));
    final controller =
        TextEditingController(text: visibleTitle == _title ? _title : '');
    final form = GlobalKey<FormState>();
    final title = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
                scrollable: true,
                title: const Text('Ubah nama chat'),
                content: Form(
                    key: form,
                    child: TextFormField(
                        controller: controller,
                        autofocus: true,
                        maxLength: 120,
                        validator: (value) => (value ?? '').trim().isEmpty
                            ? 'Isi nama chat.'
                            : null,
                        decoration:
                            const InputDecoration(labelText: 'Nama chat'))),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Batal')),
                  FilledButton(
                      onPressed: () {
                        if (form.currentState!.validate())
                          Navigator.pop(context, controller.text.trim());
                      },
                      child: const Text('Simpan nama'))
                ]));
    await Future<void>.delayed(const Duration(milliseconds: 250));
    controller.dispose();
    if (mounted && title != null && scope == _scope && thread == _threadId)
      await _update({'title': title});
  }

  Future<void> _delete() async {
    if (_locked || _threadId == null) return;
    final scope = _scope, thread = _threadId;
    final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                scrollable: true,
                title: const Text('Hapus chat?'),
                content: Text(
                    'Chat “${visibleAiText(_title, diagnostics: AccessStore.instance.can('log'))}”, pesan, dan lampirannya akan dihapus. Data rekening dan transaksi tetap tersimpan.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Batal')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Hapus chat'))
                ]));
    if (!mounted || accepted != true || scope != _scope || thread != _threadId)
      return;
    setState(() {
      _saving = true;
    });
    try {
      await _service.deleteThread(_threadId!);
      if (!mounted || scope != _scope) return;
      _discardDraft();
      _attachment = null;
      _messages = [];
      _threadId = null;
      await SessionStore.instance.storage.delete(_selectionKey);
      await _load();
    } catch (error) {
      if (mounted && scope == _scope)
        setState(() {
          _error = _friendly(error);
        });
    } finally {
      if (mounted && scope == _scope)
        setState(() {
          _saving = false;
        });
    }
  }

  Future<void> _history() async {
    if (_locked) return;
    final bound = _scope;
    if (_threadId == null) await _load();
    if (!mounted || _threadId == null) return;
    try {
      final scope = _scope, threads = await _service.threads();
      if (!mounted || scope != _scope) return;
      _threads = threads;
    } catch (error) {
      if (mounted)
        setState(() {
          _error = _friendly(error);
        });
      return;
    }
    final selected = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (context) => Theme(
            data: chatTheme(Theme.of(context)),
            child: _HistorySheet(threads: _threads, selected: _threadId)));
    if (!mounted || selected == null || bound != _scope) return;
    _question.clear();
    await _load(
        fresh: selected == 'new',
        selected: selected == 'new' ? null : selected);
  }

  Future<void> _attach() async {
    if (_locked || !_fileSupported) return;
    if (_threadId == null) await _load();
    if (!mounted || _threadId == null) return;
    final scope = _scope, thread = _threadId!;
    final revision = _revision;
    String? uploaded;
    String? cacheId;
    _uploadCancelled = false;
    setState(() {
      _uploadStatus = 'Memilih file…';
      _error = null;
    });
    try {
      final file = await _media.pick();
      cacheId = file?.cacheId;
      if (file == null ||
          _uploadCancelled ||
          !_current(revision, scope) ||
          thread != _threadId) return;
      _discardDraft();
      _attachment = null;
      setState(() {
        _uploadStatus = 'Memeriksa dan membaca file…';
      });
      var result =
          await _service.upload(thread, file.bytes, file.name, file.mediaType);
      uploaded = result['id'];
      for (final page in result['ocrPages'] as List) {
        if (_uploadCancelled ||
            !_current(revision, scope) ||
            thread != _threadId) throw AiCancelled();
        setState(() {
          _uploadStatus = 'Membaca halaman $page dari ${result['pages']}…';
        });
        final bytes = await _media.renderPage(page as int, cacheId: cacheId);
        if (_uploadCancelled ||
            !_current(revision, scope) ||
            thread != _threadId) throw AiCancelled();
        result = await _service.upload(
            thread, bytes, 'halaman-$page.jpg', 'image/jpeg',
            id: uploaded, page: page);
      }
      if (result['ready'] != true)
        throw ApiError('Lampiran belum siap dibaca. Unggah kembali.');
      if (!_uploadCancelled &&
          _current(revision, scope) &&
          thread == _threadId) {
        setState(() {
          _attachment = result;
        });
        uploaded = null;
      }
    } catch (error) {
      if (!_uploadCancelled && _current(revision, scope))
        setState(() {
          _error = _friendly(error);
        });
    } finally {
      if (uploaded != null && scope == _scope)
        unawaited(_service
            .discardAttachment(thread, uploaded)
            .catchError((Object _) {}));
      try {
        await _media.release(cacheId: cacheId);
      } catch (_) {
        /* The server draft remains retryable if local cleanup fails. */
      }
      if (_current(revision, scope))
        setState(() {
          _uploadStatus = null;
          _uploadCancelled = false;
        });
    }
  }

  void _cancelUpload() {
    _uploadCancelled = true;
    _service.cancel();
    setState(() {
      _uploadStatus = 'Membatalkan lampiran…';
    });
  }

  Future<void> _dictate() async {
    if (_locked || !_voiceSupported) return;
    final scope = _scope;
    setState(() {
      _listening = true;
      _error = null;
    });
    try {
      final text = await _media.dictate(_language);
      if (mounted &&
          scope == _scope &&
          text != null &&
          text.trim().isNotEmpty) {
        final draft = '${_question.text.trim()} ${text.trim()}'.trim();
        _question.text = draft.length > 2000 ? draft.substring(0, 2000) : draft;
        _inputFocus.requestFocus();
      }
    } catch (error) {
      if (mounted && scope == _scope)
        setState(() {
          _error = _friendly(error);
        });
    } finally {
      if (mounted && scope == _scope)
        setState(() {
          _listening = false;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Theme(
        data: chatTheme(Theme.of(context)),
        child: Scaffold(
            body: SafeArea(
                child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 920),
                        child: Column(children: [
                          if (!_compactInput) ...[
                            Padding(
                                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                                child: Row(children: [
                                  IconButton(
                                      tooltip: 'Kembali',
                                      onPressed: () =>
                                          Navigator.maybePop(context),
                                      icon:
                                          const Icon(Icons.arrow_back_rounded)),
                                  IconButton(
                                      tooltip: 'Buka daftar chat',
                                      onPressed: _locked || !_enabled
                                          ? null
                                          : _history,
                                      icon: const Icon(
                                          Icons.view_sidebar_outlined)),
                                  IconButton(
                                      tooltip: 'Chat baru',
                                      onPressed: _locked || !_enabled
                                          ? null
                                          : () {
                                              _question.clear();
                                              _load(fresh: true);
                                            },
                                      icon: const Icon(Icons.edit_square)),
                                  Expanded(
                                      child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 8),
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Row(children: [
                                                  const IfinMark(size: 16),
                                                  const SizedBox(width: 6),
                                                  Flexible(
                                                      child: Text('Tebby',
                                                          style:
                                                              Theme.of(context)
                                                                  .textTheme
                                                                  .bodySmall))
                                                ]),
                                                const SizedBox(height: 4),
                                                Text(
                                                    _loading
                                                        ? 'Memuat chat…'
                                                        : visibleAiText(_title,
                                                            diagnostics:
                                                                AccessStore
                                                                    .instance
                                                                    .can(
                                                                        'log')),
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .titleSmall),
                                              ]))),
                                  PopupMenuButton<String>(
                                      tooltip: 'Menu chat',
                                      enabled: !_locked && _threadId != null,
                                      onSelected: (value) {
                                        if (value == 'rename') _rename();
                                        if (value == 'reload')
                                          _load(selected: _threadId);
                                        if (value == 'delete') _delete();
                                      },
                                      itemBuilder: (_) => const [
                                            PopupMenuItem(
                                                value: 'rename',
                                                child: Text('Ubah nama')),
                                            PopupMenuItem(
                                                value: 'reload',
                                                child:
                                                    Text('Muat ulang riwayat')),
                                            PopupMenuItem(
                                                value: 'delete',
                                                child: Text('Hapus chat'))
                                          ]),
                                ])),
                            Divider(height: 1, color: cs.outline),
                          ],
                          Expanded(
                              child: Stack(children: [
                            if (_loading)
                              Center(
                                  child: Semantics(
                                      liveRegion: true,
                                      child:
                                          const Text('Memulihkan percakapan…')))
                            else
                              ListView.builder(
                                  controller: _scroll,
                                  padding:
                                      const EdgeInsets.fromLTRB(20, 24, 20, 20),
                                  itemCount: _messages.length +
                                      (_streaming == null ? 0 : 1) +
                                      1,
                                  itemBuilder: (context, index) {
                                    if (_messages.isEmpty &&
                                        _streaming == null &&
                                        index == 0) return _empty();
                                    if (index < _messages.length)
                                      return _message(_messages[index],
                                          latest:
                                              index == _messages.length - 1 &&
                                                  !_busy);
                                    if (_streaming != null &&
                                        index == _messages.length)
                                      return _message(_streaming!,
                                          pending: true);
                                    return _tail();
                                  }),
                            if (_latest)
                              Positioned(
                                  bottom: 8,
                                  right: 16,
                                  child: IconButton.filledTonal(
                                      tooltip: 'Pesan terbaru',
                                      onPressed: _jump,
                                      icon: const Icon(
                                          Icons.arrow_downward_rounded))),
                          ])),
                          _composer(),
                        ]))))));
  }

  Widget _empty() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Apa yang ingin Anda ketahui?',
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        const Text(
            'Lihat data keuangan atau siapkan perubahan untuk Anda tinjau.'),
        const SizedBox(height: 24),
        for (final example in suggestions)
          Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.all(16)),
                  onPressed: !_enabled || _locked
                      ? null
                      : () {
                          _question.text = example;
                          _inputFocus.requestFocus();
                        },
                  child: Text(example))),
        if (_threadId == null && _enabled)
          TextButton(
              onPressed: _locked ? null : _load,
              child: const Text('Buka percakapan tersimpan')),
        _tail(),
      ]);
  Widget _tail() =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_activity != null) AiActivityButton(activity: _activity!),
        if (_error == null && !_locked && _messages.lastOrNull?.role == 'user')
          OutlinedButton(
              onPressed: () => _send(retry: true),
              child: const Text('Coba lagi')),
        if (_error != null)
          Semantics(
              liveRegion: true,
              child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                      border: Border.all(
                          color: Theme.of(context).colorScheme.error),
                      borderRadius: BorderRadius.circular(16)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(_error!),
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          OutlinedButton(
                              onPressed: _locked
                                  ? null
                                  : () => _threadId == null
                                      ? _bootstrap()
                                      : _load(selected: _threadId),
                              child: const Text('Muat ulang')),
                          if (_messages.any((m) => m.role == 'user') &&
                              !(_messages.lastOrNull?.hasProposalPart ?? false))
                            FilledButton(
                                onPressed:
                                    _locked ? null : () => _send(retry: true),
                                child: const Text('Coba lagi')),
                        ])
                      ]))),
      ]);
  Widget _message(AgentMessage message,
      {bool pending = false, bool latest = false}) {
    final mine = message.role == 'user', cs = Theme.of(context).colorScheme;
    final text = visibleAiText(message.text,
        diagnostics: AccessStore.instance.can('log'));
    final doc = message.metadata['attachment'];
    return Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
            crossAxisAlignment:
                mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              Text(mine ? 'Anda' : 'Tebby',
                  style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Container(
                  margin: EdgeInsets.only(left: mine ? 24 : 0),
                  padding: EdgeInsets.all(mine ? 16 : 0),
                  decoration: BoxDecoration(
                      color: mine ? cs.primaryContainer : null,
                      borderRadius: BorderRadius.circular(18)),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (doc is Map)
                          Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.description_outlined),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: Text(
                                            '${visibleAiText(doc['name'], diagnostics: AccessStore.instance.can('log'))}\n${doc['pages']} halaman'))
                                  ])),
                        if (text.isNotEmpty)
                          MarkdownBody(
                              data: text,
                              selectable: true,
                              softLineBreak: true,
                              styleSheet: MarkdownStyleSheet.fromTheme(
                                      Theme.of(context))
                                  .copyWith(
                                      p: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                              color: mine
                                                  ? cs.onPrimaryContainer
                                                  : cs.onSurface,
                                              height: 1.7))),
                        if (!pending)
                          for (final proposal in message.proposals)
                            _proposal(proposal, latest: latest),
                      ])),
              if (!mine && text.isNotEmpty && !pending)
                IconButton(
                    tooltip: 'Salin jawaban',
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: text));
                      if (mounted)
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Jawaban tersalin.')));
                    },
                    icon: const Icon(Icons.copy_outlined, size: 20)),
            ]));
  }

  Widget _proposal(Map<String, dynamic> proposal, {required bool latest}) {
    final state = _actions[proposal['proposalId']], status = state?['status'];
    final titles = {
      'create_account': 'Tambah rekening',
      'update_account': 'Edit rekening',
      'create_category': 'Tambah kategori',
      'update_category': 'Edit kategori',
      'create_transaction': 'Tambah transaksi',
      'update_transaction': 'Edit transaksi'
    };
    final statuses = {
      'pending': 'Tinjau rincian sebelum menyimpan.',
      'applying':
          'Perubahan sedang diproses. Periksa status untuk melihat hasilnya.',
      'applied': 'Perubahan tersimpan.',
      'declined': 'Usulan ditolak. Data tidak diubah.',
      'expired': 'Usulan kedaluwarsa. Minta Tebby menyiapkan usulan baru.',
      'unknown':
          'Hasil penyimpanan belum pasti. Periksa data sebelum meminta perubahan baru.'
    };
    return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            border: Border.all(
                color: Theme.of(context).colorScheme.onSurfaceVariant),
            borderRadius: BorderRadius.circular(16)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(titles[proposal['tool']] ?? 'Usulan perubahan',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          for (final entry in proposal['summary'] as List)
            if (visibleAiEntryLabel(entry['label']))
              Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${entry['label']}',
                            style: Theme.of(context).textTheme.bodySmall),
                        Text(visibleAiText(entry['value'],
                            diagnostics: AccessStore.instance.can('log')))
                      ])),
          Semantics(
              liveRegion: true,
              child: Text(state?['error'] as String? ??
                  statuses[status] ??
                  'Periksa status usulan sebelum melanjutkan.')),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (status == 'pending' && latest) ...[
              FilledButton(
                  onPressed: _locked ||
                          !AccessStore.instance
                              .can(aiToolMenus[proposal['tool']]!, 'initiate')
                      ? null
                      : () => _decide(proposal, 'approve'),
                  child: const Text('Setujui & simpan')),
              OutlinedButton(
                  onPressed:
                      _locked ? null : () => _decide(proposal, 'decline'),
                  child: const Text('Tolak')),
            ],
            OutlinedButton(
                onPressed: _locked
                    ? null
                    : () async {
                        final scope = _scope, thread = _threadId;
                        try {
                          final result =
                              await _service.action(thread!, proposal);
                          if (mounted && scope == _scope && thread == _threadId)
                            setState(() {
                              _actions[proposal['proposalId']] = result;
                            });
                        } catch (error) {
                          if (mounted && scope == _scope)
                            setState(() {
                              _actions[proposal['proposalId']] = {
                                'error': _friendly(error)
                              };
                            });
                        }
                      },
                child: const Text('Periksa status')),
            if (latest &&
                status == 'applied' &&
                state?['continuationStarted'] != true)
              TextButton(
                  onPressed:
                      _locked ? null : () => _continue(proposal['proposalId']),
                  child: const Text('Lanjutkan tugas')),
          ]),
        ]));
  }

  Widget _composer() {
    final cs = Theme.of(context).colorScheme;
    if (_compactInput) {
      return Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
                child: TextField(
                    controller: _question,
                    focusNode: _inputFocus,
                    enabled: _enabled && !_locked,
                    maxLength: 2000,
                    minLines: 1,
                    maxLines: 1,
                    decoration: const InputDecoration(
                        labelText: 'Pesan untuk Tebby', counterText: ''))),
            const SizedBox(width: 8),
            if (_busy)
              IconButton.filled(
                  tooltip: 'Hentikan respons',
                  onPressed: _stop,
                  icon: const Icon(Icons.stop_rounded))
            else
              IconButton.filled(
                  tooltip: 'Kirim pesan',
                  onPressed: _locked ||
                          !_enabled ||
                          (_question.text.trim().isEmpty && _attachment == null)
                      ? null
                      : () => _send(),
                  icon: const Icon(Icons.arrow_upward_rounded)),
          ]));
    }
    return Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (MediaQuery.sizeOf(context).height > 500 &&
                  MediaQuery.viewInsetsOf(context).bottom == 0)
                Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                        'Tebby dapat keliru. Periksa kembali informasi penting.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall)),
              Container(
                  padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                  decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      border: Border.all(color: cs.onSurfaceVariant),
                      borderRadius: BorderRadius.circular(22)),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_attachment != null || _uploadStatus != null)
                          Row(children: [
                            const Icon(Icons.description_outlined),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Semantics(
                                    liveRegion: true,
                                    child: Text(
                                        _uploadStatus ??
                                            '${visibleAiText(_attachment!['name'], diagnostics: AccessStore.instance.can('log'))} · ${_attachment!['pages']} halaman',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis))),
                            if (_attachment != null && !_locked)
                              IconButton(
                                  tooltip: 'Lepas lampiran',
                                  onPressed: () {
                                    _discardDraft();
                                    setState(() {
                                      _attachment = null;
                                    });
                                  },
                                  icon: const Icon(Icons.close_rounded))
                            else if (_uploadStatus != null)
                              IconButton(
                                  tooltip: 'Batalkan lampiran',
                                  onPressed:
                                      _uploadCancelled ? null : _cancelUpload,
                                  icon: const Icon(Icons.close_rounded)),
                          ]),
                        TextField(
                            controller: _question,
                            focusNode: _inputFocus,
                            enabled: _enabled && !_locked,
                            minLines: 1,
                            maxLines:
                                MediaQuery.sizeOf(context).height < 450 ? 2 : 4,
                            maxLength: 2000,
                            textInputAction: TextInputAction.newline,
                            decoration: const InputDecoration(
                                labelText: 'Pesan untuk Tebby',
                                hintText: 'Tanya atau kelola keuangan…',
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                counterText: '',
                                filled: false,
                                contentPadding:
                                    EdgeInsets.symmetric(vertical: 10))),
                        Row(children: [
                          if (_fileSupported)
                            IconButton(
                                tooltip: 'Lampirkan PDF atau foto',
                                onPressed:
                                    _locked || !_enabled ? null : _attach,
                                icon: const Icon(Icons.add_rounded)),
                          Expanded(
                              child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: PopupMenuButton<String>(
                                      tooltip: 'Mode persetujuan',
                                      enabled: !_locked && _threadId != null,
                                      onSelected: _changeMode,
                                      itemBuilder: (_) => approvalLabels.entries
                                          .map((e) => PopupMenuItem(
                                              value: e.key,
                                              child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(e.value),
                                                    Text(
                                                        approvalDescriptions[
                                                            e.key]!,
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .bodySmall)
                                                  ])))
                                          .toList(),
                                      child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                              minHeight: 48),
                                          child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                    Icons.shield_outlined,
                                                    size: 20),
                                                const SizedBox(width: 6),
                                                Flexible(
                                                    child: Text(
                                                        approvalLabels[_mode]!,
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .labelMedium)),
                                                const Icon(
                                                    Icons
                                                        .keyboard_arrow_down_rounded,
                                                    size: 18)
                                              ]))))),
                          if (_voiceSupported)
                            PopupMenuButton<String>(
                                tooltip: 'Input suara',
                                enabled: !_locked && _enabled,
                                onSelected: (value) {
                                  _language = value;
                                  _dictate();
                                },
                                icon: const Icon(Icons.mic_none_rounded),
                                itemBuilder: (_) => const [
                                      PopupMenuItem(
                                          value: 'id-ID',
                                          child:
                                              Text('Dikte bahasa Indonesia')),
                                      PopupMenuItem(
                                          value: 'en-US',
                                          child: Text('Dikte bahasa Inggris'))
                                    ]),
                          const SizedBox(width: 4),
                          if (_busy)
                            IconButton.filled(
                                tooltip: 'Hentikan respons',
                                onPressed: _stop,
                                icon: const Icon(Icons.stop_rounded))
                          else
                            IconButton.filled(
                                tooltip: 'Kirim pesan',
                                onPressed: _locked ||
                                        !_enabled ||
                                        (_question.text.trim().isEmpty &&
                                            _attachment == null)
                                    ? null
                                    : () => _send(),
                                icon: const Icon(Icons.arrow_upward_rounded)),
                        ]),
                      ])),
            ]));
  }
}

class _HistorySheet extends StatefulWidget {
  final List<Map<String, dynamic>> threads;
  final String? selected;
  const _HistorySheet({required this.threads, this.selected});
  @override
  State<_HistorySheet> createState() => _HistorySheetState();
}

class _HistorySheetState extends State<_HistorySheet> {
  String _search = '';
  @override
  Widget build(BuildContext context) {
    final filtered = widget.threads
        .where((t) =>
            '${t['title']}'.toLowerCase().contains(_search.toLowerCase()))
        .toList();
    return SizedBox(
        height: MediaQuery.sizeOf(context).height * .9,
        child: Padding(
            padding: EdgeInsets.fromLTRB(
                20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
            child: SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  Row(children: [
                    Expanded(
                        child: Text('Daftar chat',
                            style: Theme.of(context).textTheme.titleLarge)),
                    IconButton(
                        tooltip: 'Tutup daftar chat',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded))
                  ]),
                  TextField(
                      autofocus: false,
                      decoration: const InputDecoration(
                          labelText: 'Cari chat',
                          prefixIcon: Icon(Icons.search_rounded)),
                      onChanged: (v) => setState(() {
                            _search = v;
                          })),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                      onPressed: () => Navigator.pop(context, 'new'),
                      icon: const Icon(Icons.edit_square),
                      label: const Text('Chat baru')),
                  const SizedBox(height: 12),
                  filtered.isEmpty
                      ? const Center(child: Text('Tidak ada chat yang cocok.'))
                      : ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 4),
                          itemBuilder: (context, index) {
                            final thread = filtered[index];
                            return ListTile(
                                selected: thread['id'] == widget.selected,
                                leading: const Icon(
                                    Icons.chat_bubble_outline_rounded),
                                title: Text(visibleAiText(thread['title'],
                                    diagnostics:
                                        AccessStore.instance.can('log'))),
                                subtitle: Text(approvalLabels[validApprovalMode(
                                    thread['approvalMode'])]!),
                                onTap: () =>
                                    Navigator.pop(context, thread['id']));
                          }),
                ]))));
  }
}
