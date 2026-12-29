import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:akunkeuangan_mobile/service/bank_notification_service.dart';

class MemoryBankBridge implements BankNotificationBridge {
  final records = <String, Map<String, dynamic>>{};
  final stream = StreamController<dynamic>.broadcast();
  final updates = <Map<String, dynamic>>[];
  bool failSaving = false, failSaved = false;
  @override
  Stream<dynamic> get events => stream.stream;
  @override
  Future<Object?> invoke(String method, [Map<String, dynamic>? args]) async {
    if (method == 'status')
      return {
        'supported': true,
        'enabled': true,
        'permissionGranted': true,
        'ownerMatches': true
      };
    if (method == 'list')
      return records.values
          .where((r) => r['owner'] == args?['owner'])
          .map((r) => Map<String, dynamic>.from(r))
          .toList();
    if (method == 'update') {
      final row = records[args!['id']];
      if (row == null || row['owner'] != args['owner'])
        throw StateError('Owner mismatch');
      final patch = Map<String, dynamic>.from(args['patch'] as Map);
      if (failSaving && patch['status'] == 'saving')
        throw StateError('Disk full');
      if (failSaved && patch['status'] == 'saved')
        throw StateError('Disk unavailable');
      updates.add(patch);
      row.addAll(patch);
      return Map<String, dynamic>.from(row);
    }
    return null;
  }
}

class FakeBankBackend implements BankNotificationBackend {
  bool permission = true, offline = false;
  final accountRows = <Map<String, dynamic>>[
    {'id': 17}
  ];
  final categoryRows = <Map<String, dynamic>>[
    {
      'id': 7,
      'category_type': 1,
      'akunKeuangan': {'id': 17}
    },
    {
      'id': 8,
      'category_type': 2,
      'akunKeuangan': {'id': 17}
    },
  ];
  final transactionRows = <Map<String, dynamic>>[];
  final payloads = <Map<String, dynamic>>[];
  final requestOwners = <String>[];
  Completer<void>? holdCreate, holdTransactions;
  bool throwCreate = false;
  @override
  Future<bool> refreshPermissions(BankSession session) async {
    requestOwners.add(session.requestScope);
    if (offline) throw Exception('Network unavailable');
    return permission;
  }

  @override
  Future<List<Map<String, dynamic>>> accounts(BankSession session) async =>
      accountRows;
  @override
  Future<List<Map<String, dynamic>>> categories(
          BankSession session, String account) async =>
      categoryRows;
  @override
  Future<List<Map<String, dynamic>>> transactions(
      BankSession session, String account, String marker) async {
    expect(marker, startsWith('[IFINBANK:'));
    await holdTransactions?.future;
    return transactionRows;
  }

  @override
  Future<void> create(BankSession session, Map<String, dynamic> payload) async {
    payloads.add(payload);
    requestOwners.add(session.requestScope);
    await holdCreate?.future;
    if (throwCreate) throw TimeoutException('Response was lost');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemoryBankBridge bridge;
  late FakeBankBackend backend;
  late BankSession session;
  late BankNotificationService service;

  Future<void> createService() async {
    service = BankNotificationService.forTesting(
        bridge: bridge, backend: backend, session: () => session);
    await service.refresh();
  }

  BankNotificationItem getItem() => service.items.single;
  setUp(() async {
    session = const BankSession('http://local:9091', 'Vito', 'first-token');
    bridge = MemoryBankBridge();
    backend = FakeBankBackend();
    bridge.records['capture-1'] = {
      'id': 'capture-1',
      'owner': session.owner,
      'bank': 'OCTO',
      'amount': 125000.50,
      'description': 'Transfer dari contoh',
      'direction': 'income',
      'occurredAt': DateTime(2026, 10, 28, 10).millisecondsSinceEpoch,
      'status': 'queued',
      'accountId': '17',
      'categoryId': '7'
    };
    await createService();
  });
  tearDown(() async {
    service.dispose();
    await bridge.stream.close();
  });

  test('owner survives token refresh but separates host, identity and logout',
      () {
    expect(session.owner,
        const BankSession('http://local:9091/', 'vito', 'new-token').owner);
    expect(session.owner,
        isNot(const BankSession('http://local:9090', 'vito', 't').owner));
    expect(session.owner,
        isNot(const BankSession('http://local:9091', 'another', 't').owner));
    expect(
        const BankSession('http://local:9091', 'vito', '', authenticated: false)
            .owner,
        isEmpty);
    expect(session.owner, isNot(contains(session.token)));
  });

  test('draft remains local and editable offline including unknown direction',
      () async {
    backend.offline = true;
    await service.saveDraft(getItem(),
        accountId: '',
        categoryId: '',
        direction: 0,
        description: 'Keterangan pilihan',
        amount: 99000);
    expect(getItem().description, 'Keterangan pilihan');
    expect(getItem().amount, 99000);
    expect(getItem().direction, 0);
    final result = await service.submit(getItem());
    expect(result.state, BankSubmitState.queued);
    expect(backend.payloads, isEmpty);
    service.dispose();
    await createService();
    expect(getItem().description, 'Keterangan pilihan');
    expect(getItem().state, 'queued');
  });

  test('double tap commits durable sending before exactly one POST', () async {
    backend.holdCreate = Completer<void>();
    final first = service.submit(getItem());
    await Future<void>.delayed(Duration.zero);
    expect(bridge.records['capture-1']!['status'], 'saving');
    expect(backend.payloads, hasLength(1));
    final second = await service.submit(getItem());
    expect(second.state, BankSubmitState.blocked);
    backend.holdCreate!.complete();
    expect((await first).state, BankSubmitState.saved);
    expect(backend.payloads, hasLength(1));
    final payload = backend.payloads.single;
    expect(payload['idAkunKeuangan'], 17);
    expect(payload['category'], {'id': 7});
    expect(payload['nominal'], 125000.50);
    expect(payload['externalreference'], '[IFINBANK:capture-1]');
    expect(payload['description'], contains('[IFINBANK:capture-1]'));
    expect(
        bridge.records['capture-1'].toString(), isNot(contains(session.token)));
  });

  test('timeout and restart reconcile without blindly retrying a POST',
      () async {
    backend.throwCreate = true;
    expect((await service.submit(getItem())).state, BankSubmitState.uncertain);
    expect(backend.payloads, hasLength(1));
    service.dispose();
    await createService();
    expect(getItem().canEdit, false);
    expect((await service.submit(getItem())).state, BankSubmitState.uncertain);
    expect(backend.payloads, hasLength(1));
    backend.transactionRows
        .add({'id': 901, 'externalreference': getItem().marker});
    expect((await service.submit(getItem())).state, BankSubmitState.reconciled);
    expect(backend.payloads, hasLength(1));
    expect(getItem().state, 'saved');
  });

  test('process death after durable saving is recovered as uncertain',
      () async {
    bridge.records['capture-1']!['status'] = 'saving';
    service.dispose();
    await createService();
    expect(getItem().state, 'uncertain');
    expect((await service.submit(getItem())).state, BankSubmitState.uncertain);
    expect(backend.payloads, isEmpty);
  });

  test('successful POST with local save failure stays uncertain and reconciles',
      () async {
    bridge.failSaved = true;
    final result = await service.submit(getItem());
    expect(result.state, BankSubmitState.uncertain);
    expect(getItem().state, 'uncertain');
    bridge.failSaved = false;
    backend.transactionRows
        .add({'id': 902, 'description': 'Transfer\n${getItem().marker}'});
    expect((await service.submit(getItem())).state, BankSubmitState.reconciled);
    expect(backend.payloads, hasLength(1));
  });

  test('failure to persist sending prevents any backend write', () async {
    bridge.failSaving = true;
    expect((await service.submit(getItem())).state, BankSubmitState.queued);
    expect(backend.payloads, isEmpty);
    expect(getItem().state, 'queued');
  });

  test('fresh permission, account and category direction gates prevent writes',
      () async {
    backend.permission = false;
    await service.submit(getItem());
    expect(backend.payloads, isEmpty);
    backend.permission = true;
    await service.saveDraft(getItem(), accountId: '99', categoryId: '7');
    await service.submit(getItem());
    expect(backend.payloads, isEmpty);
    await service.saveDraft(getItem(), accountId: '17', categoryId: '8');
    await service.submit(getItem());
    expect(getItem().lastError, contains('arah'));
    expect(backend.payloads, isEmpty);
    await service.saveDraft(getItem(), accountId: '17', categoryId: '7');
    backend.categoryRows.first['akunKeuangan'] = {'id': 99};
    await service.submit(getItem());
    expect(getItem().lastError, contains('rekening'));
    expect(backend.payloads, isEmpty);
  });

  test(
      'session switch during validation never sends or exposes old owner draft',
      () async {
    backend.holdTransactions = Completer<void>();
    final pending = service.submit(getItem());
    await Future<void>.delayed(Duration.zero);
    session =
        const BankSession('http://local:9091', 'another-user', 'another-token');
    backend.holdTransactions!.complete();
    await pending;
    expect(backend.payloads, isEmpty);
    await service.refresh();
    expect(service.items, isEmpty);
    expect(bridge.records['capture-1']!['status'], 'queued');
  });

  test('session switch after POST keeps durable marker for old owner',
      () async {
    backend.holdCreate = Completer<void>();
    final pending = service.submit(getItem());
    await Future<void>.delayed(Duration.zero);
    final previous = session;
    session =
        const BankSession('http://local:9091', 'another-user', 'another-token');
    backend.holdCreate!.complete();
    expect((await pending).state, BankSubmitState.uncertain);
    expect(bridge.records['capture-1']!['status'], 'saving');
    session = previous;
    await service.refresh();
    expect(getItem().state, 'uncertain');
    expect(backend.payloads, hasLength(1));
  });

  test('existing marker prevents send; duplicate markers require review',
      () async {
    backend.transactionRows.addAll([
      {'id': 1, 'externalreference': getItem().marker},
      {'id': 2, 'description': getItem().marker},
    ]);
    expect((await service.submit(getItem())).state, BankSubmitState.uncertain);
    expect(backend.payloads, isEmpty);
    backend.transactionRows.removeLast();
    expect((await service.submit(getItem())).state, BankSubmitState.reconciled);
    expect(backend.payloads, isEmpty);
  });

  test(
      'similar notification requires explicit review while real repeats remain possible',
      () async {
    bridge.records['capture-1']!['possibleDuplicateId'] = 'capture-older';
    await service.refresh();
    await service.submit(getItem());
    expect(backend.payloads, isEmpty);
    await service.saveDraft(getItem(),
        accountId: '17', categoryId: '7', duplicateReviewed: true);
    expect((await service.submit(getItem())).state, BankSubmitState.saved);
    expect(backend.payloads, hasLength(1));
  });
}
