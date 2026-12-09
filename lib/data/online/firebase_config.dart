import 'package:firebase_core/firebase_core.dart';

/// Configurazione del progetto Firebase (dal file google-services.json).
///
/// Questi valori non sono segreti: finiscono comunque dentro l'APK. Chi puo'
/// leggere e scrivere lo decidono le regole in `firestore.rules`.
/// Se e' null il draft online resta disattivato.
// ignore: unnecessary_nullable_for_final_variable_declarations
const FirebaseOptions? firebaseOptions = FirebaseOptions(
  apiKey: 'AIzaSyDqOtKP70lXXQo6pVfSkeDb9fuwgOPEEfQ',
  appId: '1:553534932149:android:bb6d4d318b79d02cd62afc',
  messagingSenderId: '553534932149',
  projectId: 'magic-draft-92fb2',
  storageBucket: 'magic-draft-92fb2.firebasestorage.app',
);
