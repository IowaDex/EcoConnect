import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../models/rejection_reason.dart';

/// What the staff chose: the text stored as the rejection reason and the
/// advice the resident will see.
class RejectionChoice {
  const RejectionChoice({required this.reason, required this.advice});

  final String reason;
  final String advice;
}

/// Asks the staff why the resident's ID is being rejected. Returns null when
/// cancelled; otherwise the reason text and its advice.
Future<RejectionChoice?> showRejectionReasonDialog(
  BuildContext context, {
  required String title,
}) {
  return showDialog<RejectionChoice>(
    context: context,
    builder: (_) => _RejectionReasonDialog(title: title),
  );
}

class _RejectionReasonDialog extends StatefulWidget {
  const _RejectionReasonDialog({required this.title});

  final String title;

  @override
  State<_RejectionReasonDialog> createState() => _RejectionReasonDialogState();
}

class _RejectionReasonDialogState extends State<_RejectionReasonDialog> {
  final _other = TextEditingController();
  RejectionReason? _selected;
  String? _error;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  bool get _isOther => _selected?.code == RejectionReason.otherCode;

  String get _advice => _isOther || _selected == null
      ? RejectionReason.fallbackAdvice
      : _selected!.advice;

  void _submit() {
    final selected = _selected;
    if (selected == null) {
      setState(() => _error = 'Pick a reason first.');
      return;
    }
    if (_isOther) {
      final typed = _other.text.trim();
      if (typed.isEmpty) {
        setState(() => _error = 'Type the reason for the resident.');
        return;
      }
      Navigator.of(context).pop(
        RejectionChoice(reason: typed, advice: RejectionReason.fallbackAdvice),
      );
      return;
    }
    Navigator.of(
      context,
    ).pop(RejectionChoice(reason: selected.label, advice: selected.advice));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<RejectionReason>(
              initialValue: _selected,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Reason (shown to the resident)',
              ),
              hint: const Text('Select a reason'),
              items: [
                for (final reason in RejectionReason.options)
                  DropdownMenuItem(
                    value: reason,
                    child: Text(
                      reason.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() {
                _selected = value;
                _error = null;
              }),
            ),
            if (_isOther) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _other,
                autofocus: true,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Reason (shown to the resident)',
                  hintText: 'Explain what needs to be corrected',
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
              ),
            ],
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.cream,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.sage.withValues(alpha: 0.7),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'ADVICE SHOWN TO THE RESIDENT',
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: AppColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _advice,
                    style: const TextStyle(
                      fontSize: 11,
                      height: 1.4,
                      color: AppColors.textDark,
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.danger,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          child: const Text('Reject'),
        ),
      ],
    );
  }
}
