import 'package:firebase_core/firebase_core.dart';

/// Configurazione del progetto Firebase (dal file google-services.json).
///
/// Questi valori non sono segreti: finiscono comunque dentro l'APK. Chi puo'
/// leggere e scrivere lo decidono le regole in `firestore.rules`.
/// Se sono vuoti il draft online resta disattivato.
const FirebaseOptions? firebaseOptions = null;
