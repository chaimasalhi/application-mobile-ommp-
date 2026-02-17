import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

/// URL Realtime Database OMMP (europe-west1)
const _databaseUrl =
    'https://ommp-f8137-default-rtdb.europe-west1.firebasedatabase.app';

/// Service d'authentification Firebase pour OMMP
/// Supporte: Email/Password, Google, Facebook, Apple
class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();
  late final FirebaseDatabase _database = FirebaseDatabase.instanceFor(
    app: Firebase.app(),
    databaseURL: _databaseUrl,
  );

  User? get currentUser => _auth.currentUser;

  /// Connexion avec Google
  Future<UserCredential?> signInWithGoogle() async {
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return null;

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final userCredential = await _auth.signInWithCredential(credential);

      if (userCredential.user != null) {
        await _saveUserProfile(
          uid: userCredential.user!.uid,
          email: userCredential.user!.email ?? '',
          fullName: userCredential.user!.displayName ?? 'Utilisateur Google',
          serviceType: null,
        );
      }

      return userCredential;
    } catch (e) {
      rethrow;
    }
  }

  /// Connexion avec Facebook
  Future<UserCredential?> signInWithFacebook() async {
    try {
      final LoginResult result = await FacebookAuth.instance.login();

      if (result.status == LoginStatus.success && result.accessToken != null) {
        final credential = FacebookAuthProvider.credential(
          result.accessToken!.tokenString,
        );

        final userCredential = await _auth.signInWithCredential(credential);

        if (userCredential.user != null) {
          final userData = await FacebookAuth.instance.getUserData();
          final fullName = userData['name'] as String? ??
              userCredential.user!.displayName ??
              'Utilisateur Facebook';

          await _saveUserProfile(
            uid: userCredential.user!.uid,
            email: userCredential.user!.email ?? userData['email'] ?? '',
            fullName: fullName,
            serviceType: null,
          );
        }

        return userCredential;
      }
      return null;
    } catch (e) {
      rethrow;
    }
  }

  /// Connexion avec Apple (iOS/macOS obligatoire, optionnel sur Android)
  Future<UserCredential?> signInWithApple() async {
    try {
      final appleCredential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );

      final oauthCredential = OAuthProvider('apple.com').credential(
        idToken: appleCredential.identityToken,
        accessToken: appleCredential.authorizationCode,
      );

      final userCredential = await _auth.signInWithCredential(oauthCredential);

      if (userCredential.user != null) {
        final fullName = appleCredential.givenName != null ||
                appleCredential.familyName != null
            ? '${appleCredential.givenName ?? ''} ${appleCredential.familyName ?? ''}'
                .trim()
            : userCredential.user!.displayName ?? 'Utilisateur Apple';

        await _saveUserProfile(
          uid: userCredential.user!.uid,
          email: userCredential.user!.email ??
              appleCredential.email ??
              '${userCredential.user!.uid}@privaterelay.appleid.com',
          fullName: fullName.isNotEmpty ? fullName : 'Utilisateur Apple',
          serviceType: null,
        );
      }

      return userCredential;
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      rethrow;
    } catch (e) {
      rethrow;
    }
  }

  /// Apple Sign In disponible (iOS 13+, macOS 10.15+, Android)
  bool get isAppleSignInAvailable =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS ||
      defaultTargetPlatform == TargetPlatform.android;

  /// Inscription avec email et mot de passe + enregistrement du profil
  Future<UserCredential?> signUp({
    required String email,
    required String password,
    required String fullName,
    String? serviceType,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      if (credential.user != null) {
        await credential.user!.updateDisplayName(fullName.trim());

        await _saveUserProfile(
          uid: credential.user!.uid,
          email: email.trim(),
          fullName: fullName.trim(),
          serviceType: serviceType,
        );

        await credential.user!.sendEmailVerification();
      }

      return credential;
    } on FirebaseAuthException {
      rethrow;
    }
  }

  /// Enregistre le profil utilisateur dans Realtime Database
  Future<void> _saveUserProfile({
    required String uid,
    required String email,
    required String fullName,
    String? serviceType,
  }) async {
    await _database.ref('users/$uid').set({
      'email': email,
      'fullName': fullName,
      'serviceType': serviceType ?? 'Non spécifié',
      'createdAt': ServerValue.timestamp,
      'emailVerified': true,
    });
  }

  /// Connexion avec email et mot de passe
  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) async {
    return await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Envoi de l'email de réinitialisation du mot de passe
  Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  /// Déconnexion (inclut Google Sign Out)
  Future<void> signOut() async {
    await _googleSignIn.signOut();
    await FacebookAuth.instance.logOut();
    await _auth.signOut();
  }

  /// Vérifie si l'email est vérifié
  bool get isEmailVerified => _auth.currentUser?.emailVerified ?? false;

  /// Envoie à nouveau l'email de vérification
  Future<void> sendEmailVerification() async {
    await _auth.currentUser?.sendEmailVerification();
  }
}
