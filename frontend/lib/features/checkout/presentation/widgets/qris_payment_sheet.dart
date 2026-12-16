import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

const _ink = Color(0xFF111827);
const _teal = Color(0xFF0E3436);
const _tealSoft = Color(0xFFE6F4F1);
const _cream = Color(0xFFFBF9FF);
const _muted = Color(0xFF5B6270);
const _line = Color(0xFFE5E3EF);
const _qrisRed = Color(0xFFDC2626);

/// Interactive demo QRIS payment modal rendered entirely offline without
/// external image or plugin dependencies.
class QrisPaymentSheet extends StatefulWidget {
  const QrisPaymentSheet({
    super.key,
    required this.amount,
    required this.buyerName,
    required this.merchantName,
  });

  final int amount;
  final String buyerName;
  final String merchantName;

  /// Displays the QRIS sheet and returns `true` when the user confirms demo
  /// payment, or `false`/`null` when cancelled.
  static Future<bool?> show(
    BuildContext context, {
    required int amount,
    required String buyerName,
    required String merchantName,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => QrisPaymentSheet(
        amount: amount,
        buyerName: buyerName,
        merchantName: merchantName,
      ),
    );
  }

  @override
  State<QrisPaymentSheet> createState() => _QrisPaymentSheetState();
}

class _QrisPaymentSheetState extends State<QrisPaymentSheet> {
  static const int _initialSeconds = 15 * 60;
  late int _secondsRemaining;
  Timer? _countdownTimer;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _secondsRemaining = _initialSeconds;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining <= 1) {
        timer.cancel();
        setState(() => _secondsRemaining = 0);
        return;
      }
      setState(() => _secondsRemaining -= 1);
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  String get _formattedTimer {
    final minutes = (_secondsRemaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_secondsRemaining % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String get _paymentRef {
    final rawHash =
        Object.hash(widget.amount, widget.buyerName, widget.merchantName) &
            0xFFFFFF;
    final code = rawHash.toRadixString(16).toUpperCase().padLeft(6, '0');
    return 'QRIS-TRF-$code';
  }

  String _rupiah(int amount) =>
      'Rp ${amount.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')}';

  TextStyle _titleStyle(double size, {Color color = _ink}) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: FontWeight.w800,
        color: color,
      );

  TextStyle _bodyStyle(
    double size, {
    Color color = _ink,
    FontWeight weight = FontWeight.w500,
  }) =>
      GoogleFonts.plusJakartaSans(
        fontSize: size,
        fontWeight: weight,
        color: color,
      );

  Future<void> _copyReference() async {
    await Clipboard.setData(ClipboardData(text: _paymentRef));
    if (!mounted) return;
    setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: const BoxDecoration(
        color: _cream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _qrisRed,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'QRIS',
                    style: _titleStyle(11, color: Colors.white),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('QRIS Payment', style: _titleStyle(16)),
                      Text(
                        'Demo Instant Payment',
                        style: _bodyStyle(11, color: _muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  tooltip: 'Close QRIS sheet',
                  icon: const Icon(Icons.close_rounded, color: _ink),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _line),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.merchantName.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _titleStyle(13),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'NMID: ID1020304050607',
                              style: _bodyStyle(11, color: _muted),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _tealSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.timer_outlined,
                              size: 14,
                              color: _teal,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _formattedTimer,
                              style: _bodyStyle(
                                12,
                                color: _teal,
                                weight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _line, width: 1.2),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'STANDAR PEMBAYARAN NASIONAL',
                          style: _bodyStyle(
                            9,
                            color: _muted,
                            weight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox.square(
                          dimension: 184,
                          child: CustomPaint(
                            painter: _QrisMatrixPainter(
                              seedText:
                                  '${widget.amount}|${widget.buyerName}|$_paymentRef',
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        InkWell(
                          onTap: _copyReference,
                          borderRadius: BorderRadius.circular(999),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: _copied ? _tealSoft : _cream,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: _copied ? _teal : _line,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _copied
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.copy_rounded,
                                  size: 14,
                                  color: _copied ? _teal : _muted,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _copied ? 'Copied! $_paymentRef' : _paymentRef,
                                  style: _bodyStyle(
                                    11,
                                    color: _copied ? _teal : _ink,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: _cream,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _line),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Total Payment',
                                style: _bodyStyle(11, color: _muted),
                              ),
                              Text(
                                'Buyer: ${widget.buyerName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: _bodyStyle(11, color: _ink),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          _rupiah(widget.amount),
                          style: _titleStyle(17, color: _teal),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: _tealSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 16, color: _teal),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Demo QRIS · Simulated instant confirmation, no real funds deducted.',
                      style: _bodyStyle(11, color: _teal, weight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _ink,
                      side: const BorderSide(color: _line),
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      'Cancel',
                      style: _bodyStyle(13, weight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(context).pop(true),
                    style: FilledButton.styleFrom(
                      backgroundColor: _teal,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.verified_rounded, size: 18),
                    label: Text(
                      'Confirm Paid (Demo)',
                      style: _bodyStyle(
                        13,
                        color: Colors.white,
                        weight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _QrisMatrixPainter extends CustomPainter {
  _QrisMatrixPainter({required this.seedText});

  final String seedText;
  static const int _gridSize = 25;

  @override
  void paint(Canvas canvas, Size size) {
    final darkPaint = Paint()..color = _ink;
    final lightPaint = Paint()..color = Colors.white;
    final accentPaint = Paint()..color = _teal;

    canvas.drawRect(Offset.zero & size, lightPaint);

    final cell = size.width / _gridSize;
    final matrix = _buildMatrix();

    for (var r = 0; r < _gridSize; r++) {
      for (var c = 0; c < _gridSize; c++) {
        if (!matrix[r][c]) continue;
        canvas.drawRect(
          Rect.fromLTWH(c * cell, r * cell, cell + 0.35, cell + 0.35),
          darkPaint,
        );
      }
    }

    // Center badge matching QRIS merchant card styling without obscuring finders.
    final centerRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: cell * 5,
      height: cell * 5,
    );
    final rrect = RRect.fromRectAndRadius(
      centerRect,
      Radius.circular(cell * 0.9),
    );
    canvas.drawRRect(rrect, lightPaint);
    final innerRect = RRect.fromRectAndRadius(
      centerRect.deflate(cell * 0.45),
      Radius.circular(cell * 0.6),
    );
    canvas.drawRRect(innerRect, accentPaint);

    final tp = TextPainter(
      text: TextSpan(
        text: 'T',
        style: TextStyle(
          color: Colors.white,
          fontSize: cell * 2.5,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(
        (size.width - tp.width) / 2,
        (size.height - tp.height) / 2,
      ),
    );
  }

  List<List<bool>> _buildMatrix() {
    final grid = List.generate(
      _gridSize,
      (_) => List<bool>.filled(_gridSize, false),
    );
    final reserved = List.generate(
      _gridSize,
      (_) => List<bool>.filled(_gridSize, false),
    );

    void markFinder(int topRow, int leftCol) {
      for (var dr = -1; dr <= 7; dr++) {
        for (var dc = -1; dc <= 7; dc++) {
          final r = topRow + dr;
          final c = leftCol + dc;
          if (r < 0 || r >= _gridSize || c < 0 || c >= _gridSize) continue;
          reserved[r][c] = true;
          final inOuter = dr >= 0 && dr <= 6 && dc >= 0 && dc <= 6;
          if (!inOuter) {
            grid[r][c] = false;
            continue;
          }
          final onBorder = dr == 0 || dr == 6 || dc == 0 || dc == 6;
          final inCore = dr >= 2 && dr <= 4 && dc >= 2 && dc <= 4;
          grid[r][c] = onBorder || inCore;
        }
      }
    }

    markFinder(0, 0);
    markFinder(0, _gridSize - 7);
    markFinder(_gridSize - 7, 0);

    // Alignment pattern near bottom-right (16, 16) for version 2 geometry.
    for (var dr = 0; dr < 5; dr++) {
      for (var dc = 0; dc < 5; dc++) {
        final r = 16 + dr;
        final c = 16 + dc;
        reserved[r][c] = true;
        final onEdge = dr == 0 || dr == 4 || dc == 0 || dc == 4;
        grid[r][c] = onEdge || (dr == 2 && dc == 2);
      }
    }

    // Timing patterns on row 6 and col 6.
    for (var i = 8; i < _gridSize - 8; i++) {
      reserved[6][i] = true;
      grid[6][i] = i.isEven;
      reserved[i][6] = true;
      grid[i][6] = i.isEven;
    }

    // Deterministic bit stream seeded from checkout amount and buyer.
    var state = seedText.codeUnits.fold<int>(
      0x811C9DC5,
      (acc, code) => ((acc ^ code) * 0x01000193) & 0x7FFFFFFF,
    );
    for (var r = 0; r < _gridSize; r++) {
      for (var c = 0; c < _gridSize; c++) {
        if (reserved[r][c]) continue;
        state = (state * 1103515245 + 12345) & 0x7FFFFFFF;
        grid[r][c] = ((state >> 16) & 1) == 1;
      }
    }
    return grid;
  }

  @override
  bool shouldRepaint(covariant _QrisMatrixPainter oldDelegate) =>
      oldDelegate.seedText != seedText;
}
