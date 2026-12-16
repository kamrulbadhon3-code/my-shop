import 'package:firebase_core/firebase_core.dart';

// Paste these 4 values from your Firebase project (see README).
const firebaseOptions = FirebaseOptions(
  apiKey: 'PASTE_API_KEY',
  appId: 'PASTE_APP_ID',
  messagingSenderId: 'PASTE_SENDER_ID',
  projectId: 'PASTE_PROJECT_ID',
);

// Gmail addresses that get the Admin panel (lowercase).
// Use the SAME address in firestore.rules.
const adminEmails = ['admin@gmail.com'];
