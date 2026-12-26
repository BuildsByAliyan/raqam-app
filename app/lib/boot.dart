import 'dart:async';

import 'package:flutter/material.dart';

/// App khulte hi logo dikhata hai aur peeche data load karta hai.
/// Load fail ho to black screen ke bajaye wajah likhi aati hai.
class BootScreen extends StatefulWidget {
  const BootScreen({super.key, required this.load, required this.builder});

  final Future<void> Function() load;
  final WidgetBuilder builder;

  @override
  State<BootScreen> createState() => _BootScreenState();
}

class _BootScreenState extends State<BootScreen> {
  late final Future<bool> _ready = widget
      .load()
      .timeout(const Duration(seconds: 20))
      .then((_) => true);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _ready,
      builder: (context, snapshot) {
        if (snapshot.data == true) return widget.builder(context);
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            backgroundColor: const Color(0xFF0C1010),
            body: snapshot.hasError
                ? ErrorPanel(
                    message: '${snapshot.error}\n\n${snapshot.stackTrace}')
                : Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset('assets/images/logo.png', width: 96),
                        const SizedBox(height: 28),
                        const CircularProgressIndicator(
                            color: Color(0xFFF7931E)),
                      ],
                    ),
                  ),
          ),
        );
      },
    );
  }
}

class ErrorPanel extends StatelessWidget {
  const ErrorPanel({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        color: const Color(0xFF0C1010),
        padding: const EdgeInsets.fromLTRB(20, 48, 20, 20),
        child: SingleChildScrollView(
          child: Text(
            'RAQAM mein masla aaya. Is screen ka screenshot bhejein.\n\n$message',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }
}
