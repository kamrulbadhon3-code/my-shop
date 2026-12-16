import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'common.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  final emp = TextEditingController();
  final pass = TextEditingController();
  bool signup = false, busy = false, hide = true;
  String? error;

  String _msg(String code) {
    switch (code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Wrong email or password.';
      case 'email-already-in-use':
        return 'This email already has an account. Try signing in.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      case 'invalid-email':
        return 'Enter a valid email address.';
      case 'network-request-failed':
        return 'No internet connection.';
      default:
        return 'Something went wrong. Try again.';
    }
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final auth = FirebaseAuth.instance;
      if (signup) {
        final c = await auth.createUserWithEmailAndPassword(
            email: email.text.trim(), password: pass.text);
        await db.collection('users').doc(c.user!.uid).set({
          'name': name.text.trim(),
          'email': email.text.trim().toLowerCase(),
          'employeeId': emp.text.trim(),
          'wishlist': [],
          'createdAt': Timestamp.now(),
        });
      } else {
        await auth.signInWithEmailAndPassword(
            email: email.text.trim(), password: pass.text);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => error = _msg(e.code));
    } catch (_) {
      if (mounted) setState(() => error = 'Something went wrong. Try again.');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final st = context.watch<AppSettings>();
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: AppLogo(b64: st.logo, size: 64)),
                    const SizedBox(height: 16),
                    Text(
                      signup ? 'Create account' : 'Welcome back',
                      textAlign: TextAlign.center,
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      signup
                          ? 'Sign up once to start shopping at ${st.name}'
                          : 'Sign in to ${st.name}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 24),
                    if (signup) ...[
                      TextFormField(
                        controller: name,
                        decoration: const InputDecoration(
                            labelText: 'Full name', prefixIcon: Icon(Icons.person_outline)),
                        validator: req,
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                          labelText: 'Gmail', prefixIcon: Icon(Icons.mail_outline)),
                      validator: (v) =>
                          (v ?? '').contains('@') ? null : 'Enter a valid email',
                    ),
                    const SizedBox(height: 12),
                    if (signup) ...[
                      TextFormField(
                        controller: emp,
                        decoration: const InputDecoration(
                            labelText: 'Employee ID', prefixIcon: Icon(Icons.badge_outlined)),
                        validator: req,
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: pass,
                      obscureText: hide,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(hide ? Icons.visibility_off : Icons.visibility),
                          onPressed: () => setState(() => hide = !hide),
                        ),
                      ),
                      validator: (v) =>
                          (v ?? '').length >= 6 ? null : 'At least 6 characters',
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(error!, style: TextStyle(color: cs.error)),
                      ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: busy ? null : submit,
                      child: busy
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : Text(signup ? 'Create account' : 'Sign in'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        signup = !signup;
                        error = null;
                      }),
                      child: Text(signup
                          ? 'Already have an account? Sign in'
                          : 'New here? Create account'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
