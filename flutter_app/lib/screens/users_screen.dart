/// screens/users_screen.dart - Padanan pages/UsersPage.jsx (web): CRUD user
/// v2 + warning kerusakan password.
library;

import 'package:flutter/material.dart';

import '../service/diagnostics.dart';

import '../config.dart';
import '../service/access_store.dart';
import '../service/api.dart';
import '../service/session_store.dart';
import '../util/format.dart';
import '../util/list_page.dart';
import '../theme.dart';
import '../widgets/app_sheet.dart';
import '../widgets/common.dart';
import '../widgets/paged_rows.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  String _search = '';
  late final _list =
      PagedList((page) => api.pageUsers(search: _search, page: page))
        ..addListener(_changed);

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _reload() => _list.reload();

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
    final created = await showFormSheet(context,
        title: 'Tambah pengguna',
        submitLabel: 'Buat pengguna',
        children: [
          TextFormField(
              controller: name,
              validator: requiredField('Isi nama pengguna.'),
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nama *')),
          TextFormField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              validator: requiredField('Isi email pengguna.'),
              decoration: const InputDecoration(
                  labelText: 'Email *', helperText: 'Dipakai untuk masuk')),
          TextField(
              controller: username,
              decoration:
                  const InputDecoration(labelText: 'Nama pengguna (opsional)')),
          PasswordField(
              controller: password, label: 'Kata sandi *', isNew: true),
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
                                value: selectedProfiles.contains(entry.key),
                                onChanged: (selected) => updateSelection(() {
                                      if (selected == true) {
                                        selectedProfiles.add(entry.key);
                                      } else {
                                        selectedProfiles.remove(entry.key);
                                      }
                                    })),
                        ])),
          DropdownButtonFormField<int>(
            isExpanded: true,
            style: Theme.of(context).textTheme.bodyMedium,
            initialValue: activation,
            decoration: const InputDecoration(labelText: 'Status awal'),
            items: kActivationLabels.entries
                .map(
                    (l) => DropdownMenuItem(value: l.key, child: Text(l.value)))
                .toList(),
            onChanged: (v) => activation = v ?? 1,
          ),
        ], onSubmit: () async {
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
      return true;
    });
    if (!created) return;
    _snack('Pengguna berhasil dibuat.');
    _reload();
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
    if (!mounted) return;
    final saved = await showFormSheet(context,
        title: 'Ubah pengguna',
        submitLabel: 'Simpan',
        children: [
          Callout(tone: 'warn', text: kNotes['userUpdateBreaksPassword']!),
          TextFormField(
              controller: name,
              validator: requiredField('Isi nama pengguna.'),
              decoration: const InputDecoration(labelText: 'Nama *')),
          TextFormField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              validator: requiredField('Isi email pengguna.'),
              decoration: const InputDecoration(labelText: 'Email *')),
          TextField(
              controller: username,
              decoration:
                  const InputDecoration(labelText: 'Nama pengguna (opsional)')),
          DropdownButtonFormField<int>(
            isExpanded: true,
            style: Theme.of(context).textTheme.bodyMedium,
            initialValue:
                kActivationLabels.containsKey(activation) ? activation : null,
            decoration: const InputDecoration(labelText: 'Status'),
            items: kActivationLabels.entries
                .map(
                    (l) => DropdownMenuItem(value: l.key, child: Text(l.value)))
                .toList(),
            onChanged: (v) => activation = v ?? 1,
          ),
        ], onSubmit: () async {
      if (self &&
          !await _confirm('Ubah akun sendiri?',
              'Pastikan Anda bisa masuk dengan identitas baru.',
              confirmLabel: 'Lanjutkan')) return false;
      await api.updateUser(fresh, {
        'name': name.text,
        'username': username.text,
        'email': email.text,
        'activationType': activation,
      });
      return true;
    });
    if (!saved) return;
    _snack('Data pengguna diperbarui.');
    _reload();
  }

  /// Detail user: GET by-id (fallback ke baris list bila body kosong).
  Future<void> _openDetail(Map<String, dynamic> row) async {
    Map<String, dynamic> fresh = row;
    try {
      final detail = await api.getUser('${row['id']}');
      if (detail != null) fresh = detail;
    } catch (_) {}
    if (!mounted) return;
    await showDetailSheet(context,
        title: 'Detail pengguna',
        name: '${fresh['name'] ?? 'Tanpa nama'}',
        pairs: [
          ('Email', '${fresh['email'] ?? 'Belum ada'}'),
          ('Nama pengguna', '${fresh['username'] ?? 'Belum ada'}'),
          ('Status', activationLabel(fresh['identActivationType'])),
          ('Dibuat', fmtDateTime(effectiveDate(fresh))),
        ],
        raw: fresh,
        secondary: AccessStore.instance.can('users', 'initiate')
            ? (
                'Ubah',
                () => _openEdit(fresh),
              )
            : null);
  }

  Future<void> _handleDelete(Map<String, dynamic> row) async {
    final deleted = await confirmDelete(context,
        title: 'Hapus pengguna?',
        message: 'Pengguna “${row['name'] ?? row['email'] ?? '-'}” akan '
            'dihapus dan tidak bisa masuk lagi.',
        inUse: 'Pengguna masih memiliki kantong. '
            'Kantongnya harus dihapus oleh pemiliknya dulu.',
        delete: () => api.deleteUser('${row['id']}'));
    if (!deleted) return;
    _snack('Pengguna dihapus.');
    if (mounted) await _reload();
  }

  void _snack(String message, {bool error = false}) {
    if (mounted) showSnack(context, message, error: error);
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = AccessStore.instance.can('users', 'initiate');
    final canDelete = AccessStore.instance.can('users', 'approve');
    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
        onRefresh: _reload,
        child: ListView(padding: kScreenPadding, children: [
          PageHeader(title: 'Pengguna', actions: [
            if (canEdit)
              FilledButton.icon(
                  onPressed: _openCreate,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Tambah'))
          ]),
          ListSearchField(
              label: 'Cari pengguna',
              hint: 'Nama, email, atau username',
              onChanged: (v) {
                setState(() => _search = v);
                _list.searchChanged(v);
              }),
          const SizedBox(height: AppSpace.md),
          PagedRows(
              list: _list,
              loadingText: 'Memuat pengguna…',
              noun: 'pengguna',
              empty: EmptyState(
                  icon: Icons.people_alt_outlined,
                  text: _search.trim().isEmpty
                      ? 'Belum ada pengguna.'
                      : 'Tidak ada pengguna yang cocok.',
                  hint: _search.trim().isEmpty
                      ? null
                      : 'Coba nama atau email lain.'),
              builder: (i) {
                final u = _list.rows[i];
                final self = _isCurrentUser(u);
                final name = '${u['name'] ?? u['email'] ?? '(tanpa nama)'}';
                return AppRow(
                    onTap: () => _openDetail(u),
                    leading: MediaQuery.textScalerOf(context).scale(1) > 1.3
                        ? null
                        : ExcludeSemantics(
                            child: CircleAvatar(
                                backgroundColor: scheme.primaryContainer,
                                child: Text(_initials(name),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(
                                            color:
                                                scheme.onPrimaryContainer)))),
                    title: name,
                    badge: self ? const ToneBadge('Anda', tone: 'info') : null,
                    subtitle: [u['email'], u['username']]
                        .whereType<String>()
                        .where((s) => s.isNotEmpty)
                        .join(' · '),
                    trailing: !canEdit
                        ? null
                        : PopupMenuButton<String>(
                            tooltip: 'Kelola $name',
                            onSelected: (action) {
                              if (action == 'edit') _openEdit(u);
                              if (action == 'delete') _handleDelete(u);
                            },
                            itemBuilder: (_) => [
                                  const PopupMenuItem(
                                      value: 'edit', child: Text('Ubah')),
                                  // Server mewajibkan level Approve dan
                                  // menolak menghapus akun sendiri.
                                  if (canDelete && !self)
                                    PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Hapus',
                                            style:
                                                TextStyle(color: scheme.error)))
                                ]));
              })
        ]));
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
