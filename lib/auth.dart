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
  final phone = TextEditingController();
  final emp = TextEditingController();
  final section = TextEditingController();
  final dept = TextEditingController();
  final company = TextEditingController();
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
        return 'Error: $code';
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
        final np = normPhone(phone.text);
        final taken = await db.collection('phoneIndex').doc(np).get();
        if (taken.exists) {
          if (mounted) {
            setState(() {
              error = 'This mobile number is already registered.';
              busy = false;
            });
          }
          return;
        }
        final c = await auth.createUserWithEmailAndPassword(
            email: email.text.trim(), password: pass.text);
        await db.collection('phoneIndex').doc(np).set(
            {'email': email.text.trim().toLowerCase(), 'uid': c.user!.uid});
        await db.collection('users').doc(c.user!.uid).set({
          'name': name.text.trim(),
          'email': email.text.trim().toLowerCase(),
          'phone': np,
          'employeeId': emp.text.trim(),
          'section': section.text.trim(),
          'department': dept.text.trim(),
          'company': company.text.trim(),
          'wishlist': [],
          'createdAt': Timestamp.now(),
        });
      } else {
        var id = email.text.trim();
        if (!id.contains('@')) {
          final d = await db.collection('phoneIndex').doc(normPhone(id)).get();
          if (!d.exists) {
            if (mounted) {
              setState(() {
                error = 'No account found with this mobile number.';
                busy = false;
              });
            }
            return;
          }
          id = '${d.data()?['email']}';
        }
        await auth.signInWithEmailAndPassword(email: id, password: pass.text);
        // make sure this account can also sign in with its mobile number
        try {
          final u = (await userRef.get()).data() ?? {};
          final np = normPhone('${u['phone'] ?? ''}');
          if (np.length == 11) {
            await db.collection('phoneIndex').doc(np).set(
                {'email': (me!.email ?? '').toLowerCase(), 'uid': me!.uid});
          }
        } catch (_) {}
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => error = _msg(e.code));
    } catch (e) {
      if (mounted) setState(() => error = 'Error: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  Widget _field(TextEditingController c, String label, IconData icon,
      {TextInputType? type, String? Function(String?)? validator}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        keyboardType: type,
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
        validator: validator ?? req,
      ),
    );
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
                      _field(name, 'Employee name', Icons.person_outline),
                    ],
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextFormField(
                        controller: email,
                        keyboardType:
                            signup ? TextInputType.emailAddress : TextInputType.text,
                        decoration: InputDecoration(
                            labelText: signup ? 'Email' : 'Email or mobile no',
                            prefixIcon: const Icon(Icons.mail_outline)),
                        validator: signup
                            ? (v) => (v ?? '').contains('@') ? null : 'Enter a valid email'
                            : req,
                      ),
                    ),
                    if (signup) ...[
                      _field(phone, 'Mobile no', Icons.phone_outlined,
                          type: TextInputType.phone,
                          validator: (v) => normPhone(v ?? '').length == 11
                              ? null
                              : 'Enter an 11 digit mobile number'),
                      _field(emp, 'Employee ID', Icons.badge_outlined),
                      _field(company, 'Company name', Icons.business_outlined),
                      _field(dept, 'Department', Icons.account_tree_outlined),
                      _field(section, 'Section', Icons.groups_outlined),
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
