import 'package:flutter/material.dart';
import '../theme.dart';
import '../services/firebase_service.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  bool _loading = false;

  Future<void> _signIn() async {
    setState(() => _loading = true);
    try {
      // On Android, signInWithProvider opens the Google account picker
      // as a native overlay — NOT a browser redirect. This is correct.
      // The "missing initial state" error only happens if you accidentally
      // call signInWithRedirect (web-only API) on mobile.
      final result = await FirebaseService.signInWithGoogle();
      if (result == null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sign-in cancelled or failed. Try again.')),
        );
      }
      // On success, FirebaseAuth.authStateChanges() emits automatically
      // and AppShell's StreamBuilder navigates — no manual navigation needed.
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sign-in error: $e'), backgroundColor: C.red),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Spacer(),
          Text('LIFE',  style: F.orb(size: 48, color: C.text)),
          Text('TRACK', style: F.orb(size: 48, color: C.orange)),
          Text('PRO',   style: F.orb(size: 48, color: C.text)),
          const SizedBox(height: 12),
          Container(width: 60, height: 3, color: C.orange),
          const SizedBox(height: 20),
          Text(
            'Your personal mission control for\nfuel, telemetry, budget & flight plan.',
            style: F.raj(size: 14, color: C.muted),
          ),
          const Spacer(),
          GestureDetector(
            onTap: _loading ? null : _signIn,
            child: Container(
              width: double.infinity, padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: C.orange,
                borderRadius: BorderRadius.circular(12),
              ),
              child: _loading
                  ? const Center(child: SizedBox(width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)))
                  : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Container(
                        width: 22, height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                        ),
                        alignment: Alignment.center,
                        child: Text('G', style: F.orb(size: 11, color: C.orange)),
                      ),
                      const SizedBox(width: 12),
                      Text('SIGN IN WITH GOOGLE',
                          style: F.raj(size: 14, weight: FontWeight.w700, color: Colors.white)),
                    ]),
            ),
          ),
          const SizedBox(height: 16),
          Center(child: Text('BUILD 1.0.0 · MAY 2026', style: F.mono(size: 8, color: C.dim))),
          const SizedBox(height: 8),
        ]),
      )),
    );
  }
}
