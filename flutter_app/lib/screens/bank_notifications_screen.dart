import 'package:flutter/material.dart';
import '../features.dart';

import '../service/access_store.dart';
import '../service/diagnostics.dart';
import '../service/bank_notification_service.dart';
import '../store/app_store.dart';
import '../theme.dart';
import '../util/columnar.dart' show toNum;
import '../util/format.dart';
import '../widgets/brand.dart';
import '../widgets/category_selector.dart';
import '../widgets/common.dart';

bool get canUseBankInbox =>
    bankNotificationsAvailable &&
    AccessStore.instance.can('transaksi') &&
    AccessStore.instance.can('akun') &&
    AccessStore.instance.can('kategori');

Future<void> showBankNotificationEditor(
        BuildContext context, BankNotificationItem item) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => BankNotificationEditor(item: item),
    );

class BankNotificationsScreen extends StatefulWidget {
  const BankNotificationsScreen({super.key});
  @override
  State<BankNotificationsScreen> createState() =>
      _BankNotificationsScreenState();
}

class _BankNotificationsScreenState extends State<BankNotificationsScreen>
    with WidgetsBindingObserver {
  final _service = BankNotificationService.instance;
  bool _history = false;
  int _shown = 30;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _service.refresh();
  }

  Future<void> _enable(bool enabled) async {
    if (enabled) {
      final approved = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                title: const Text('Tangkap notifikasi bank?'),
                content: const SingleChildScrollView(
                    child: Text(
                        'iFintrack membaca nominal dan keterangan transaksi dari notifikasi '
                        'OCTO, myBCA, dan BCA mobile di perangkat ini. Draf disimpan di perangkat '
                        'sampai Anda memilih rekening dan kategori, lalu menyetujuinya.\n\n'
                        'Aktifkan akses notifikasi untuk iFintrack pada pengaturan Android. '
                        'Fitur dapat dimatikan kapan saja.')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Batal')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Aktifkan')),
                ],
              ));
      if (approved != true) return;
    }
    try {
      await _service.setEnabled(enabled);
      if (enabled && !_service.notificationsGranted)
        await _service.requestNotificationPermission();
      if (enabled && !_service.permissionGranted) await _service.openSettings();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(safeErrorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Notifikasi bank')),
        body: SafeArea(
            child: ContentWidth(
                child: ListenableBuilder(
          listenable: _service,
          builder: (context, _) {
            final items = _service.items
                .where((e) => _history ? !e.isPending : e.isPending)
                .toList();
            return RefreshIndicator(
                onRefresh: _service.refresh,
                child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                    children: [
                      const PageHeader(
                          title: 'Draf transaksi',
                          subtitle:
                              'Periksa nominal, pilih rekening, lalu simpan.'),
                      AppCard(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                            SwitchListTile.adaptive(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Tangkap notifikasi'),
                                subtitle: Text(_service.enabled
                                    ? 'OCTO · myBCA · BCA mobile'
                                    : 'Buat draf dari notifikasi OCTO atau BCA'),
                                value: _service.enabled,
                                onChanged: _service.supported && canUseBankInbox
                                    ? _enable
                                    : null),
                            if (_service.enabled &&
                                !_service.permissionGranted) ...[
                              const Text(
                                  'Akses notifikasi Android belum aktif.'),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                  onPressed: _service.openSettings,
                                  icon: const Icon(Icons.settings_outlined),
                                  label: const Text('Buka akses notifikasi')),
                            ],
                            if (_service.protection == 'private_storage')
                              const Padding(
                                  padding: EdgeInsets.only(bottom: 8),
                                  child: Text(
                                      'Perangkat ini memakai kunci lokal di penyimpanan privat aplikasi karena Android Keystore tidak tersedia.')),
                            if (!_service.supported)
                              const Text(
                                  'Penangkapan notifikasi tersedia pada Android.'),
                            if (_service.enabled &&
                                !_service.notificationsGranted)
                              TextButton.icon(
                                  onPressed:
                                      _service.requestNotificationPermission,
                                  icon: const Icon(
                                      Icons.notifications_active_outlined),
                                  label: const Text(
                                      'Izinkan pengingat iFintrack')),
                            if (_service.enabled &&
                                _service.permissionGranted &&
                                !_service.connected)
                              const Text(
                                  'Menunggu Android menghubungkan pembaca notifikasi. Buka kembali akses notifikasi bila belum terhubung.'),
                            if (_service.queueFull)
                              const Callout(
                                  tone: 'warn',
                                  text:
                                      'Penyimpanan antrean penuh. Selesaikan draf yang tertunda agar notifikasi baru dapat ditangkap.'),
                            const SizedBox(height: 8),
                            Text(
                                'Saat aplikasi tertutup, ketuk notifikasi iFintrack untuk memilih rekening. '
                                'Jika internet buruk, draf tetap tersedia di sini.',
                                style: Theme.of(context).textTheme.bodySmall),
                          ])),
                      if (_service.error != null)
                        Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Callout(
                                tone: 'error',
                                text: safeErrorText(_service.error))),
                      const SizedBox(height: 16),
                      Wrap(spacing: 8, children: [
                        ChoiceChip(
                            label: Text(
                                'Perlu diperiksa (${_service.pendingCount})'),
                            selected: !_history,
                            onSelected: (_) => setState(() {
                                  _history = false;
                                  _shown = 30;
                                })),
                        ChoiceChip(
                            label: const Text('Selesai'),
                            selected: _history,
                            onSelected: (_) => setState(() {
                                  _history = true;
                                  _shown = 30;
                                })),
                      ]),
                      const SizedBox(height: 12),
                      if (_service.loading) const LinearProgressIndicator(),
                      if (items.isEmpty && !_service.loading)
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 32),
                            child: EmptyState(
                                icon: Icons.notifications_none_rounded,
                                text: _history
                                    ? 'Belum ada notifikasi yang diselesaikan.'
                                    : 'Belum ada transaksi bank yang perlu diperiksa.')),
                      for (final item in items.take(_shown))
                        Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: AppCard(
                                child: InkWell(
                                    borderRadius: BorderRadius.circular(18),
                                    onTap: () => showBankNotificationEditor(
                                        context, item),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Row(children: [
                                            MenuIcon(
                                                icon: Icons
                                                    .account_balance_rounded,
                                                color: item.bank
                                                        .toUpperCase()
                                                        .contains('OCTO')
                                                    ? AppColors.expense
                                                    : AppColors.blue),
                                            const SizedBox(width: 12),
                                            Expanded(
                                                child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                  Text(item.bank,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .titleSmall),
                                                  Text(_date(item.occurredAt),
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .bodySmall),
                                                ])),
                                            const Icon(
                                                Icons.chevron_right_rounded),
                                          ]),
                                          const SizedBox(height: 12),
                                          Text(fmtMoney(item.amount),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleLarge
                                                  ?.copyWith(
                                                      color: item.direction == 1
                                                          ? AppColors.income
                                                          : item.direction == 2
                                                              ? AppColors
                                                                  .expense
                                                              : null)),
                                          const SizedBox(height: 4),
                                          Text(item.description,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis),
                                          const SizedBox(height: 8),
                                          Text(_stateLabel(item.state),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .labelMedium),
                                          if (item.duplicateCount > 0)
                                            Text(
                                                '${item.duplicateCount} notifikasi ulang digabung',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall),
                                        ])))),
                      if (items.length > _shown)
                        OutlinedButton(
                            onPressed: () => setState(() => _shown += 30),
                            child: const Text('Tampilkan 30 lainnya')),
                    ]));
          },
        ))),
      );
}

String _date(DateTime date) => '${date.day}/${date.month}/${date.year} '
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

String _stateLabel(String state) => switch (state) {
      'saved' => 'Tersimpan di rekening',
      'ignored' => 'Diabaikan',
      'saving' => 'Sedang menyimpan…',
      'uncertain' => 'Perlu cek status di server',
      _ => 'Draf tersimpan di perangkat',
    };

class BankNotificationEditor extends StatefulWidget {
  final BankNotificationItem item;
  const BankNotificationEditor({super.key, required this.item});
  @override
  State<BankNotificationEditor> createState() => _BankNotificationEditorState();
}

class _BankNotificationEditorState extends State<BankNotificationEditor> {
  final _service = BankNotificationService.instance;
  late final TextEditingController _description;
  late final String _owner;
  late String _accountId, _categoryId;
  late int _direction;
  late bool _duplicateReviewed;
  List<Map<String, dynamic>> _accounts = [], _categories = [];
  bool _loading = false, _busy = false;
  String? _error;
  int _generation = 0;
  BankNotificationItem get _item =>
      _service.items.where((e) => e.id == widget.item.id).firstOrNull ??
      widget.item;
  bool get _editable => _item.canEdit && !_busy;

  @override
  void initState() {
    super.initState();
    _owner = _service.owner;
    _service.addListener(_ownerChanged);
    _accountId = widget.item.accountId;
    _categoryId = widget.item.categoryId;
    _direction = widget.item.direction;
    _description = TextEditingController(text: widget.item.description);
    _duplicateReviewed = widget.item.duplicateReviewed;
    _load();
  }

  @override
  void dispose() {
    _service.removeListener(_ownerChanged);
    _description.dispose();
    super.dispose();
  }

  void _ownerChanged() {
    if (mounted && _owner != _service.owner) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).removeRoute(ModalRoute.of(context)!);
      });
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final accounts = await AppStore.instance.loadAll();
      final categories = _accountId.isEmpty
          ? <Map<String, dynamic>>[]
          : await AppStore.instance.loadKategori(_accountId);
      if (!mounted || generation != _generation || _owner != _service.owner)
        return;
      setState(() {
        _accounts = accounts;
        _categories = categories;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() => _error =
          'Daftar rekening/kategori belum dapat dimuat. Draf tetap tersimpan; coba lagi saat koneksi pulih.');
    } finally {
      if (mounted && generation == _generation)
        setState(() => _loading = false);
    }
  }

  Future<void> _act({bool submit = false, bool ignore = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (ignore) {
        await _service.ignore(_item);
        if (mounted) Navigator.pop(context);
        return;
      }
      if (_item.canEdit)
        await _service.saveDraft(_item,
            accountId: _accountId,
            categoryId: _categoryId,
            direction: _direction,
            description: _description.text,
            duplicateReviewed: _duplicateReviewed);
      if (submit) {
        final result = await _service.submit(_item);
        if (!mounted) return;
        if (_item.state == 'saved') {
          AppStore.instance.refresh(notify: true);
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(result.message)));
          Navigator.pop(context);
        } else {
          setState(() => _error = result.message);
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Draf disimpan di perangkat.')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final choices = {for (final a in _accounts) '${a['id']}': a};
    return PopScope(
        canPop: !_busy,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .88,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
                20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(
                        child: Text('Periksa transaksi ${item.bank}',
                            style: Theme.of(context).textTheme.titleLarge)),
                    IconButton(
                        tooltip: 'Tutup',
                        onPressed: _busy ? null : () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded)),
                  ]),
                  Text(_date(item.occurredAt),
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 18),
                  Text(fmtMoney(item.amount),
                      style: Theme.of(context).textTheme.headlineMedium),
                  if (item.fee > 0)
                    Text('Biaya administrasi: ${fmtMoney(item.fee)}. '
                        'Nominal di atas belum termasuk biaya; catat biaya secara terpisah.'),
                  const SizedBox(height: 12),
                  Text(_stateLabel(item.state)),
                  if (item.state == 'uncertain')
                    const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Callout(
                            tone: 'warn',
                            text: 'Respons penyimpanan sebelumnya belum pasti. '
                                'Periksa status di server terlebih dahulu. Aplikasi tidak mengirim ulang transaksi yang sama.')),
                  if (item.possibleDuplicateId.isNotEmpty)
                    CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title:
                            const Text('Saya sudah memeriksa transaksi serupa'),
                        subtitle: const Text(
                            'Nominal/keterangan menyerupai notifikasi lain. Centang hanya jika ini transaksi berbeda.'),
                        value: _duplicateReviewed,
                        onChanged: _editable
                            ? (v) =>
                                setState(() => _duplicateReviewed = v == true)
                            : null),
                  const SizedBox(height: 14),
                  const Text('Jenis transaksi'),
                  Wrap(spacing: 8, children: [
                    for (final choice in [(1, 'Pemasukan'), (2, 'Pengeluaran')])
                      ChoiceChip(
                          label: Text(choice.$2),
                          selected: _direction == choice.$1,
                          onSelected: _editable
                              ? (_) => setState(() {
                                    _direction = choice.$1;
                                    _categoryId = '';
                                  })
                              : null),
                  ]),
                  if (_direction == 0)
                    const Text(
                        'Pilih pemasukan atau pengeluaran setelah memeriksa notifikasi bank.'),
                  const SizedBox(height: 14),
                  if (_loading) const LinearProgressIndicator(),
                  DropdownButtonFormField<String>(
                    initialValue: _accountId.isEmpty ? null : _accountId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: 'Rekening tujuan pencatatan',
                        prefixIcon:
                            Icon(Icons.account_balance_wallet_outlined)),
                    items: [
                      if (_accountId.isNotEmpty &&
                          !choices.containsKey(_accountId))
                        DropdownMenuItem(
                            value: _accountId,
                            child: const Text(
                                'Pilihan tersimpan · muat untuk verifikasi',
                                overflow: TextOverflow.ellipsis)),
                      for (final entry in choices.entries)
                        DropdownMenuItem(
                            value: entry.key,
                            child: Text('${entry.value['name'] ?? 'Rekening'}',
                                overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: _editable && !_loading
                        ? (id) {
                            setState(() {
                              _accountId = id ?? '';
                              _categoryId = '';
                              _categories = [];
                            });
                            _load();
                          }
                        : null,
                  ),
                  const SizedBox(height: 16),
                  if (_direction != 0 &&
                      _accountId.isNotEmpty &&
                      _categories.isNotEmpty)
                    IgnorePointer(
                        ignoring: !_editable,
                        child: CategorySelector(
                            categories: _categories,
                            direction: _direction,
                            selectedId: toNum(_categoryId),
                            onChanged: (id) => setState(
                                () => _categoryId = id == null ? '' : '$id')))
                  else
                    const Text(
                        'Pilih rekening dan jenis transaksi untuk melihat kategori yang sesuai.'),
                  if (_categoryId.isNotEmpty && _categories.isEmpty)
                    Text(
                        'Pilihan kategori tersimpan. Muat daftar untuk memeriksanya.'),
                  const SizedBox(height: 16),
                  TextField(
                      controller: _description,
                      readOnly: !_editable,
                      maxLines: 4,
                      minLines: 2,
                      maxLength: 1000,
                      decoration:
                          const InputDecoration(labelText: 'Keterangan')),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Callout(tone: 'warn', text: safeErrorText(_error)),
                    if (!_busy)
                      TextButton.icon(
                          onPressed: _load,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Muat rekening & kategori lagi')),
                  ],
                  const SizedBox(height: 16),
                  if (item.isPending) ...[
                    if (AccessStore.instance.can('transaksi', 'initiate'))
                      FilledButton.icon(
                          onPressed: _busy ? null : () => _act(submit: true),
                          icon: _busy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                              : Icon(item.state == 'uncertain'
                                  ? Icons.sync_rounded
                                  : Icons.check_rounded),
                          label: Text(_busy
                              ? 'Memproses…'
                              : item.state == 'uncertain'
                                  ? 'Periksa status di server'
                                  : 'Simpan ke rekening'))
                    else
                      const Callout(
                          tone: 'warn',
                          text:
                              'Izin Initiate transaksi diperlukan untuk menyimpan ke server.'),
                    if (item.canEdit) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                          onPressed: _busy ? null : () => _act(),
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('Simpan draf, lanjut nanti')),
                      TextButton(
                          onPressed: _busy ? null : () => _act(ignore: true),
                          child: const Text('Abaikan notifikasi ini')),
                    ],
                  ],
                ]),
          ),
        ));
  }
}
