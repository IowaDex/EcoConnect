// ignore_for_file: subtype_of_sealed_class, must_be_immutable
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eco_connect/features/admin/services/user_data_cleanup.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeFirestore extends Fake implements FirebaseFirestore {
  final queries = <(String, Object, Object?)>[];

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _FakeCollection(path, this);
}

class _FakeCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _FakeCollection(this._path, this._owner);

  final String _path;
  final _FakeFirestore _owner;

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) {
    _owner.queries.add((_path, field, isEqualTo));
    return _FakeQuery();
  }

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async =>
      _EmptyQuerySnapshot();

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _FakeDocumentReference();
}

class _FakeQuery extends Fake implements Query<Map<String, dynamic>> {
  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async =>
      _EmptyQuerySnapshot();
}

class _EmptyQuerySnapshot extends Fake
    implements QuerySnapshot<Map<String, dynamic>> {
  @override
  List<QueryDocumentSnapshot<Map<String, dynamic>>> get docs => const [];
}

class _FakeDocumentReference extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  @override
  Future<void> delete() async {}
}

void main() {
  test('queries ID-number fingerprint records by their owner uid', () async {
    final firestore = _FakeFirestore();

    await UserDataCleanup(firestore: firestore).deleteAllFor('resident-1');

    expect(
      firestore.queries,
      contains(('idNumberFingerprints', 'uid', 'resident-1')),
    );
  });
}
