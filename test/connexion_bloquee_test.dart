// ignore_for_file: subtype_of_sealed_class

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trips/controller/auth.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/session.dart';

class _Personne extends Fake implements User {
  @override
  String get uid => 'awa';
}

class _Acces extends Fake implements UserCredential {
  @override
  User get user => _Personne();
}

/// Le mot de passe est bon : la session s'ouvre et lit le profil de son côté,
/// comme sur le site.
class _Auth extends Fake implements FirebaseAuth {
  bool deconnecte = false;

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    TripsSession.instance.simuler(uid: 'awa', email: email);
    await pumpEventQueue();
    return _Acces();
  }

  @override
  Future<void> signOut() async => deconnecte = true;
}

/// La base vue par une personne qui vient d'être déconnectée.
class _BaseFermee extends Fake implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _CollectionFermee();
}

class _CollectionFermee extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _DocumentFerme();
}

class _DocumentFerme extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      Future.error(
        FirebaseException(plugin: 'firestore', code: 'permission-denied'),
      );
}

void main() {
  late FakeFirebaseFirestore db;
  late _Auth auth;

  setUp(() {
    TripsSession.instance.simuler(uid: '');
    Base.firestore = db = FakeFirebaseFirestore();
    auth = _Auth();
  });

  Future<AuthLoginResult> connecter(FirebaseFirestore base) => AuthService(
    auth: auth,
    firestore: base,
  ).login(email: 'awa@exemple.ci', password: 'secret');

  Matcher refus(String debut) => throwsA(
    isA<StateError>().having((e) => e.message, 'message', startsWith(debut)),
  );

  const profil = {'name': 'Awa', 'numero': '0700000000'};

  test('compte suspendu : la session se ferme pendant la lecture', () async {
    await db.doc('users/awa').set({...profil, 'suspended': true});
    await expectLater(
      connecter(_BaseFermee()),
      refus('Ce compte est suspendu'),
    );
  });

  test('compte archivé : la session se ferme pendant la lecture', () async {
    await db.doc('users/awa').set({...profil, 'accountStatus': 'deleted'});
    await expectLater(
      connecter(_BaseFermee()),
      refus('Ce compte a été supprimé'),
    );
  });

  test('compte suspendu : le profil est lu à temps', () async {
    await db.doc('users/awa').set({...profil, 'accountStatus': 'suspended'});
    await expectLater(connecter(db), refus('Ce compte est suspendu'));
    expect(auth.deconnecte, isTrue);
  });

  test(
    'un autre refus de la base n’est pas pris pour une suspension',
    () async {
      TripsSession.instance.fermeture = 'Ce compte est suspendu.';
      await db.doc('users/awa').set(profil);
      await expectLater(
        connecter(_BaseFermee()),
        throwsA(isA<FirebaseException>()),
      );
    },
  );

  test('un compte réactivé se connecte', () async {
    await db.doc('users/awa').set({
      ...profil,
      'accountStatus': 'active',
      'suspended': false,
    });
    expect((await connecter(db)).phoneNumber, '+2250700000000');
    expect(auth.deconnecte, isFalse);
  });
}
