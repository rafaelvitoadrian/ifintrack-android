/// screens/users_screen.dart - Padanan pages/UsersPage.jsx (web): CRUD user
/// v2 + warning kerusakan password + delete khusus (hanya revisi future-ready).
library;

import 'package:flutter/material.dart';
import '../service/diagnostics.dart';

import '../config.dart';
import '../service/access_store.dart';
import '../service/api.dart';
import '../service/api_error.dart';
import '../service/session_store.dart';
import '../util/format.dart';
import '../theme.dart';
import '../widgets/common.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  List<Map<String, dynamic>>? _list;
  bool _loading = false;
  Object? _error;
  String _search = '';
  int _shown = 30;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await api.listUsers();
      if (!mounted) return;
      setState(() {
        _list = list;
        _shown = 30;
        _loading = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  List<Map<String, dynamic>> get _rows {
    final q = _search.trim().toLowerCase();
    final items = _list ?? [];
    if (q.isEmpty) return items;
    return items
        .where((u) => [
              'name',
              'email',
              'username',
            ].any((k) => '${u[k] ?? ''}'.toLowerCase().contains(q)))
        .toList();
  }

  bool _isCurrentUser(Map<String, dynamic> u) =>
      '${u['email'] ?? ''}'.trim().toLowerCase() ==
      SessionStore.instance.identity.trim().toLowerCase();

  Future<bool> _confirm(String title, String message,
      {String confirmLabel = 'Ya, lanjutkan'}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(safeErrorText(message)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(confirmLabel)),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _openCreate() async {
    final name = TextEditingController();
    final username = TextEditingController();
    final email = TextEditingController();
    final form = GlobalKey<FormState>();
    final password = TextEditingController();
    final profiles = <int, String>{};
    for (final profile in AccessStore.instance.profiles) {
      final id = int.tryParse(
          '${profile['identPermissionProfile'] ?? profile['ident'] ?? profile['id']}');
      final label =
          '${profile['permissionProfileName'] ?? profile['profileName'] ?? profile['name'] ?? ''}'
              .trim();
      if (id != null && id > 0 && label.isNotEmpty) profiles[id] = label;
    }
    final selectedProfiles = <int>{};
    var activation = 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tambah pengguna'),
        content: SingleChildScrollView(
          child: Form(
              key: form,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextFormField(
                    controller: name,
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Isi nama pengguna.'
                        : null,
                    decoration: const InputDecoration(labelText: 'Nama *')),
                const SizedBox(height: 8),
                TextField(
                    controller: username,
                    decoration: const InputDecoration(
                        labelText: 'Username (boleh kosong)')),
                const SizedBox(height: 8),
                TextFormField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Isi email pengguna.'
                        : null,
                    decoration: const InputDecoration(
                        labelText: 'Email * (identitas login)')),
                const SizedBox(height: 8),
                TextFormField(
                    controller: password,
                    validator: (v) =>
                        v == null || v.isEmpty ? 'Isi kata sandi.' : null,
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Kata sandi *',
                    )),
                const SizedBox(height: 8),
                if (profiles.isNotEmpty)
                  StatefulBuilder(
                      builder: (context, updateSelection) => ExpansionTile(
                              title: const Text('Profil izin'),
                              subtitle: Text(
                                selectedProfiles.isEmpty
                                    ? 'Belum dipilih'
                                    : '${selectedProfiles.length} dipilih',
                              ),
                              tilePadding: EdgeInsets.zero,
                              children: [
                                for (final entry in profiles.entries)
                                  CheckboxListTile(
                                      title: Text(entry.value),
                                      value:
                                          selectedProfiles.contains(entry.key),
                                      onChanged: (selected) =>
                                          updateSelection(() {
                                            if (selected == true) {
                                              selectedProfiles.add(entry.key);
                                            } else {
                                              selectedProfiles
                                                  .remove(entry.key);
                                            }
                                          })),
                              ])),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  value: activation,
                  decoration: const InputDecoration(labelText: 'Status awal'),
                  items: kActivationLabels.entries
                      .map((l) =>
                          DropdownMenuItem(value: l.key, child: Text(l.value)))
                      .toList(),
                  onChanged: (v) => activation = v ?? 1,
                ),
              ])),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(context, true);
              },
              child: const Text('Buat pengguna')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await api.createUser({
        'name': name.text,
        'username': username.text,
        'email': email.text.trim(),
        'password': password.text,
        'permissionProfiles': [
          for (final id in selectedProfiles) {'identPermissionProfile': id}
        ],
        'activationType': activation,
      });
      _snack('Pengguna berhasil dibuat.');
      _reload();
    } on Object catch (e) {
      _snack(safeErrorText(e), error: true);
    }
  }

  Future<void> _openEdit(Map<String, dynamic> row) async {
    Map<String, dynamic> fresh;
    try {
      fresh = await api.freshUser('${row['id']}');
    } on Object catch (e) {
      _snack(safeErrorText(e), error: true);
      return;
    }
    final self = _isCurrentUser(fresh);
    final name = TextEditingController(text: '${fresh['name'] ?? ''}');
    final username = TextEditingController(text: '${fresh['username'] ?? ''}');
    final email = TextEditingController(text: '${fresh['email'] ?? ''}');
    var activation =
        toNumSafe('${fresh['identActivationType'] ?? ''}')?.toInt() ?? 1;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ubah pengguna'),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          Callout(tone: 'warn', text: kNotes['userUpdateBreaksPassword']!),
          TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Nama *')),
          const SizedBox(height: 8),
          TextField(
              controller: username,
              decoration: const InputDecoration(labelText: 'Username')),
          const SizedBox(height: 8),
          TextField(
              controller: email,
              decoration: const InputDecoration(labelText: 'Email *')),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            isExpanded: true,
            value:
                kActivationLabels.containsKey(activation) ? activation : null,
            decoration: const InputDecoration(labelText: 'Status'),
            items: kActivationLabels.entries
                .map(
                    (l) => DropdownMenuItem(value: l.key, child: Text(l.value)))
                .toList(),
            onChanged: (v) => activation = v ?? 1,
          ),
        ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Simpan')),
        ],
      ),
    );
    if (ok != true) return;
    if (self) {
      final proceed = await _confirm('Konfirmasi edit akun sendiri',
          'Anda akan mengubah akun sendiri. Pastikan Anda bisa masuk dengan identitas baru.',
          confirmLabel: 'Lanjutkan');
      if (!proceed) return;
    }
    try {
      await api.updateUser(fresh, {
        'name': name.text,
        'username': username.text,
        'email': email.text,
        'activationType': activation,
      });
      _snack('Data pengguna diperbarui.');
      _reload();
    } on Object catch (e) {
      _snack(safeErrorText(e), error: true);
    }
  }

  /// Detail user: GET by-id (fallback ke baris list bila body kosong).
  Future<void> _openDetail(Map<String, dynamic> row) async {
    Map<String, dynamic> fresh = row;
    try {
      final detail = await api.getUser('${row['id']}');
      if (detail != null) fresh = detail;
    } catch (_) {}
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Detail pengguna'),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          KvList(pairs: [
            ('Nama', '${fresh['name'] ?? 'Belum ada'}'),
            ('Email', '${fresh['email'] ?? 'Belum ada'}'),
            ('Username', '${fresh['username'] ?? 'Belum ada'}'),
            ('Status', activationLabel(fresh['identActivationType'])),
            ('Dibuat', fmtDateTime(effectiveDate(fresh))),
          ]),
          const SizedBox(height: 8),
          RawJsonSection(value: fresh),
        ])),
        actions: [
          if (AccessStore.instance.can('users', 'initiate'))
            TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  _openEdit(fresh);
                },
                child: const Text('Ubah')),
          FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Tutup')),
        ],
      ),
    );
  }

  Future<void> _handleDelete(Map<String, dynamic> row) async {
    final ok = await _confirm('Hapus pengguna',
        'Hapus pengguna ${row['name'] ?? row['email']}?${diagnosticsAllowed ? '\n\n${kNotes['userDeleteNote']}' : ''}',
        confirmLabel: 'Hapus');
    if (!ok) return;
    try {
      await api.deleteUser('${row['id']}');
      _snack('Pengguna dihapus.');
      _reload();
    } on ApiError catch (err) {
      await showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Hapus gagal'),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            Callout(tone: 'error', text: safeErrorText(err.message)),
            if (err.body != null) RawJsonSection(value: err.body),
          ])),
          actions: [
            FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Tutup')),
          ],
        ),
      );
    }
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(safeErrorText(message),
            style: error
                ? TextStyle(color: Theme.of(context).colorScheme.onError)
                : null),
        backgroundColor: error ? Theme.of(context).colorScheme.error : null));
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final canEdit = AccessStore.instance.can('users', 'initiate');
    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        PageHeader(
          title: 'Pengguna',
          subtitle: 'Kelola pengguna dan status akun.',
          actions: [
            if (canEdit)
              FilledButton.icon(
                  onPressed: _openCreate,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Tambah')),
          ],
        ),
        ListSearchField(
          label: 'Cari pengguna',
          hint: 'Nama, email, atau username',
          onChanged: (v) => setState(() {
            _search = v;
            _shown = 30;
          }),
        ),
        const SizedBox(height: AppSpace.md),
        WithLoading(
          loading: _loading,
          error: _error,
          onRetry: _reload,
          text: 'Memuat pengguna…',
          child: rows.isEmpty
              ? EmptyState(
                  text: _search.trim().isEmpty
                      ? 'Belum ada pengguna.'
                      : 'Tidak ada pengguna yang cocok.',
                  hint: _search.trim().isEmpty
                      ? null
                      : 'Coba nama atau email lain.',
                )
              : Column(
                  children: [
                    ...rows.take(_shown).map((u) {
                      final self = _isCurrentUser(u);
                      final name =
                          '${u['name'] ?? u['email'] ?? '(tanpa nama)'}';
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                          onTap: () => _openDetail(u),
                          child: Row(children: [
                            if (MediaQuery.textScalerOf(context).scale(1) <=
                                1.3) ...[
                              ExcludeSemantics(
                                child: CircleAvatar(
                                  backgroundColor: scheme.primaryContainer,
                                  foregroundColor: scheme.onPrimaryContainer,
                                  child: Text(
                                    _initials(name),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleSmall?.copyWith(
                                          color: scheme.onPrimaryContainer,
                                        ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpace.md),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.titleSmall,
                                  ),
                                  if (self)
                                    const ToneBadge('Anda', tone: 'info'),
                                  if (u['email'] != null ||
                                      u['username'] != null)
                                    Text(
                                      [u['email'], u['username']]
                                          .whereType<String>()
                                          .where((s) => s.isNotEmpty)
                                          .join(' · '),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                ],
                              ),
                            ),
                            if (canEdit)
                              PopupMenuButton<String>(
                                tooltip: 'Kelola $name',
                                onSelected: (action) {
                                  if (action == 'edit') _openEdit(u);
                                  if (action == 'delete') _handleDelete(u);
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Ubah'),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(
                                      'Hapus',
                                      style: TextStyle(
                                        color: scheme.error,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ]),
                        ),
                      );
                    }),
                    if (rows.length > _shown)
                      OutlinedButton(
                        onPressed: () => setState(() => _shown += 30),
                        child: const Text('Tampilkan lainnya'),
                      ),
                  ],
                ),
        ),
      ]),
    );
  }
}

num? toNumSafe(Object? v) {
  if (v == null || v == '') return null;
  return num.tryParse('$v');
}

/// Inisial 2 huruf untuk avatar user.
String _initials(String text) {
  final parts = text
      .trim()
      .split(RegExp(r'[\s@._-]+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  final a = parts.first.characters.first;
  final b = parts.length > 1 ? parts[1].characters.first : '';
  return '$a$b'.toUpperCase();
}
