import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/demo.dart';
import '../../core/widgets.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.onStart});

  final ValueChanged<String> onStart;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _fill() {
    setState(() {
      _email.text = demoEmail;
      _password.text = demoPassword;
      _error = null;
    });
  }

  void _login() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Apna naam likhein.');
    } else if (_email.text.trim().toLowerCase() != demoEmail ||
        _password.text != demoPassword) {
      setState(() => _error = 'Demo email ya password ghalat hai.');
    } else {
      widget.onStart(name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: LogoMark(size: 72),
                ),
                const SizedBox(height: 24),
                Text('RAQAM', style: headingStyle.copyWith(fontSize: 40)),
                const Text(
                  'Har hisaab, ek hi jagah',
                  style: TextStyle(fontSize: 18, color: AppColors.tint),
                ),
                const SizedBox(height: 28),
                TextField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Aapka naam'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: true,
                  onSubmitted: (_) => _login(),
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(error, style: const TextStyle(color: AppColors.tint)),
                  ),
                const SizedBox(height: 16),
                FilledButton(onPressed: _login, child: const Text('Login')),
                TextButton(onPressed: _fill, child: const Text('Demo login bharein')),
                const Text(
                  'Yeh demo hai. Apna asli email ya password na likhein.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.mute),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
