import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Bari raqam wala purple card.
class AmountCard extends StatelessWidget {
  const AmountCard({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.purple,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: AppColors.tint)),
          FittedBox(
            child: Text(value, style: headingStyle.copyWith(fontSize: 40)),
          ),
        ],
      ),
    );
  }
}

class TileCard extends StatelessWidget {
  const TileCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  final String title;
  final String subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.tile,
        borderRadius: BorderRadius.circular(18),
        child: ListTile(
          title: Text(title),
          subtitle: Text(subtitle, style: const TextStyle(color: AppColors.mute)),
          trailing: trailing,
        ),
      ),
    );
  }
}

/// Logo ke chaar shapes, 300x300 grid par.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 48, this.color = AppColors.purple});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _LogoPainter(color));
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 300);
    const r = Radius.circular(100);
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(200, 0)
      ..arcToPoint(const Offset(300, 100), radius: r)
      ..arcToPoint(const Offset(200, 200), radius: r)
      ..lineTo(200, 100)
      ..lineTo(0, 100)
      ..close()
      ..moveTo(0, 200)
      ..arcToPoint(const Offset(100, 100), radius: r)
      ..lineTo(100, 300)
      ..lineTo(0, 300)
      ..close()
      ..moveTo(100, 200)
      ..lineTo(300, 200)
      ..lineTo(300, 300)
      ..lineTo(200, 300)
      ..arcToPoint(const Offset(100, 200), radius: r)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) => oldDelegate.color != color;
}

/// Do khaanon wala form: ek naam, ek raqam ya ginti.
Future<(String, int)?> askNameAndNumber(
  BuildContext context, {
  required String title,
  required String nameLabel,
  required String numberLabel,
}) {
  return showDialog<(String, int)>(
    context: context,
    builder: (_) => _NameNumberDialog(title, nameLabel, numberLabel),
  );
}

class _NameNumberDialog extends StatefulWidget {
  const _NameNumberDialog(this.title, this.nameLabel, this.numberLabel);

  final String title;
  final String nameLabel;
  final String numberLabel;

  @override
  State<_NameNumberDialog> createState() => _NameNumberDialogState();
}

class _NameNumberDialogState extends State<_NameNumberDialog> {
  final _name = TextEditingController();
  final _number = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _number.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final number = int.tryParse(_number.text.trim());
    if (name.isEmpty || number == null || number < 0) return;
    Navigator.of(context).pop((name, number));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              maxLength: 30,
              decoration: InputDecoration(labelText: widget.nameLabel),
            ),
            TextField(
              controller: _number,
              maxLength: 7,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: widget.numberLabel),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
