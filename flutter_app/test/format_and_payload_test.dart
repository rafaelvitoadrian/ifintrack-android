import 'package:flutter_test/flutter_test.dart';

import 'package:akunkeuangan_mobile/util/format.dart';
import 'package:akunkeuangan_mobile/util/columnar.dart';
import 'package:akunkeuangan_mobile/service/payload.dart';

void main() {
  test('fmtMoney memformat rupiah tanpa desimal', () {
    expect(fmtMoney(0), 'Rp0');
    expect(fmtMoney(1500000), 'Rp1.500.000');
    expect(fmtMoney(-250), '-Rp250');
    expect(fmtMoney('abc'), 'Rp0');
  });

  test('compactMoney singkat untuk chart', () {
    expect(compactMoney(1200000), 'Rp1.2 jt');
    expect(compactMoney(3400000000), 'Rp3.4 M');
    expect(compactMoney(1500), 'Rp2 rb');
  });

  test('parseDate menganggap timestamp backend waktu lokal', () {
    final d = parseDate('2025-03-27T17:00:00');
    expect(d, isNotNull);
    expect(d!.hour, 17); // bukan dikonversi ke UTC
    expect(parseDate('null'), isNull);
    expect(parseDate(''), isNull);
  });

  test('dateOnly mengambil yyyy-MM-dd', () {
    expect(dateOnly('2025-03-27T17:00:00'), '2025-03-27');
    expect(dateOnly('bukan-tanggal'), '');
  });

  test('rowsOf menormalkan bentuk respons list', () {
    expect(rowsOf(null), isEmpty);
    expect(rowsOf(''), isEmpty);
    expect(
        rowsOf({
          'data': [
            {'id': 1}
          ]
        }).length,
        1);
    expect(
        rowsOf([
          {'id': 2}
        ]).length,
        1);
    expect(rowsOf(<String, dynamic>{}), isEmpty);
  });

  test('parseColumnarText mem-parsing deskriptor + baris TAB', () {
    final text =
        'Name=id;Type=4;Visibility=3\tName=status;Type=6\n2277\tAWAITING_TRIGGER';
    final rows = parseColumnarText(text);
    expect(rows.length, 1);
    expect(rows[0]['id'], 2277); // Type 4 -> integer
    expect(rows[0]['status'], 'AWAITING_TRIGGER');
  });

  test('toScheduleDay membuang hubung', () {
    expect(toScheduleDay('2025-03-31'), '20250331');
    expect(toScheduleDay('20250331'), '20250331');
  });

  test('akunCreate menolak accountType kosong', () {
    expect(
        () => akunCreate({'name': 'x', 'accountType': ''}), throwsStateError);
  });

  test('akunCreate tidak mengirim saldo/idUser/accountNumber', () {
    final p = akunCreate({
      'name': ' Kas ',
      'description': 'd',
      'accountType': 85,
      'activationType': 1
    });
    expect(p['name'], 'Kas');
    expect(p['accountType'], 85);
    expect(p.containsKey('saldo'), isFalse);
    expect(p.containsKey('idUser'), isFalse);
    expect(p.containsKey('accountNumber'), isFalse);
    final lifecycle = p['lifecycleEntity'] as Map<String, dynamic>;
    expect(
        lifecycle.containsKey('identEntity'), isFalse); // dilarang saat create
    expect((lifecycle['activationType'] as Map)['identActivationType'], 1);
  });

  test('akunUpdate memakai identEntity + identRevision dari record fresh', () {
    final p = akunUpdate(
        {'id': 140, 'identRevision': 194, 'identActivationType': 1},
        {'name': 'baru', 'description': '', 'activationType': 1});
    final lifecycle = p['lifecycleEntity'] as Map<String, dynamic>;
    expect(lifecycle['identEntity'], 140);
    expect(lifecycle['identRevision'], 194);
  });

  test('userCreate wajib password', () {
    expect(() => userCreate({'name': 'a', 'email': 'x@y.z', 'password': ''}),
        throwsStateError);
  });

  // ---------------------------------------------------------------- regresi ---
  // Bug nyata yang ditemukan saat uji di BlueStacks: transaksi yang dibuat
  // aplikasi tidak muncul di kantong karena idAkunKeuangan tidak dikirim.
  test('transaksiCreate mengirim idAkunKeuangan datar (bukan akunKeuangan)',
      () {
    final p = transaksiCreate(
      name: 'Uji',
      description: '',
      jenis: 1,
      nominal: 125000,
      transactionDate: DateTime(2026, 10, 22, 2, 58),
      akunId: 630034,
      categoryId: 8237,
    );
    expect(p['idAkunKeuangan'], 630034);
    expect(p.containsKey('akunKeuangan'), isFalse);
    expect(p['jenis'], 1);
    expect(p['nominal'], 125000);
    expect(p['transactionDate'], '2026-10-22T02:58:00');
    expect((p['category'] as Map)['id'], 8237);
  });

  test('transaksiUpdate ikut memuat idAkunKeuangan', () {
    final p = transaksiUpdate(
      id: 433865,
      name: 'Uji',
      description: '',
      jenis: 2,
      nominal: 1000,
      transactionDate: DateTime(2026, 10, 22),
      akunId: 630034,
    );
    expect(p['id'], 433865);
    expect(p['idAkunKeuangan'], 630034);
    expect(p.containsKey('category'), isTrue);
    expect(p['category'], isNull,
        reason: 'Clearing a category must not preserve its old direction');
  });

  test('transaksiCreate tetap sah tanpa akunId/kategori', () {
    final p = transaksiCreate(
      name: 'x',
      description: '',
      jenis: 1,
      nominal: 1,
      transactionDate: DateTime(2026, 1, 1),
    );
    expect(p.containsKey('idAkunKeuangan'), isFalse);
    expect(p.containsKey('category'), isFalse);
  });
}
