import 'package:flutter/material.dart';

import '../../../core/design/eco_tokens.dart';
import '../../../core/utils/image_payload.dart';
import '../models/id_capture_result.dart';
import '../models/id_submission_review.dart';
import '../models/id_verification_result.dart';
import '../screens/id_capture_screen.dart';
import '../services/id_ocr_service.dart';
import '../services/id_verification_text_analyzer.dart';

class IdCaptureReviewForm extends StatefulWidget {
  const IdCaptureReviewForm({
    required this.registeredName,
    required this.onChanged,
    super.key,
  });

  static const consentVersion = '1';

  final String registeredName;
  final ValueChanged<IdSubmissionReview?> onChanged;

  @override
  State<IdCaptureReviewForm> createState() => _IdCaptureReviewFormState();
}

class _IdCaptureReviewFormState extends State<IdCaptureReviewForm> {
  final _name = TextEditingController();
  final _idNumber = TextEditingController();
  final _birthdate = TextEditingController();
  final _address = TextEditingController();
  final _ocr = IdOcrService();

  UploadPayload? _document;
  IdVerificationResult? _initialResult;
  bool _consentGiven = false;
  bool _processing = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _idNumber.dispose();
    _birthdate.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<bool> _requestConsent() async {
    if (_consentGiven) return true;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Privacy consent for ID verification'),
        content: const SingleChildScrollView(
          child: Text(
            'Under the Data Privacy Act of 2012 (RA 10173), I consent to '
            'EcoConnect capturing or selecting my ID image for identity '
            'verification. OCR will run locally on this device. The image and '
            'reviewed name, birthdate and address will be sent securely to '
            'authorized barangay staff for review. My ID number will only be '
            'used for a private duplicate check and will not be stored in my '
            'verification record. Staff approval is still required.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('I consent and continue'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return false;
    setState(() => _consentGiven = true);
    return true;
  }

  Future<void> _capture() async {
    if (!await _requestConsent() || !mounted) return;
    widget.onChanged(null);
    setState(() {
      _processing = true;
      _error = null;
      _document = null;
      _initialResult = null;
      _name.clear();
      _idNumber.clear();
      _birthdate.clear();
      _address.clear();
    });

    final capture = await Navigator.of(context).push<IdCaptureResult>(
      MaterialPageRoute(builder: (_) => const IdCaptureScreen()),
    );
    if (!mounted) return;
    if (capture == null) {
      setState(() => _processing = false);
      return;
    }

    try {
      final recognizedText = await _ocr.recognizeText(capture);
      final confidence = estimateTextConfidence(recognizedText);
      final result = const IdVerificationTextAnalyzer().analyze(
        recognizedText: recognizedText,
        ocrConfidence: confidence,
        registeredName: widget.registeredName,
      );
      final document = await UploadCodec.image(
        capture.bytes,
        fileName: _imageFilename(capture.filename),
      );
      if (!mounted) return;
      setState(() {
        _document = document;
        _initialResult = result;
        _name.text = result.extractedName ?? '';
        _idNumber.text = result.extractedIdNumber ?? '';
        _birthdate.text = result.extractedBirthdate ?? '';
        _address.text = result.extractedAddress ?? '';
        _processing = false;
      });
      _notifyChanged();
    } on UploadException catch (error) {
      if (!mounted) return;
      setState(() {
        _processing = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      // OCR failures still allow a user to enter fields manually; they never
      // prevent staff from reviewing the captured image.
      final result = const IdVerificationTextAnalyzer().analyze(
        recognizedText: '',
        ocrConfidence: 0,
        registeredName: widget.registeredName,
      );
      try {
        final document = await UploadCodec.image(
          capture.bytes,
          fileName: _imageFilename(capture.filename),
        );
        if (!mounted) return;
        setState(() {
          _document = document;
          _initialResult = result;
          _processing = false;
          _error =
              'Text could not be read automatically. Enter what you can; '
              'staff will review the submission.';
        });
        _notifyChanged();
      } on UploadException catch (error) {
        if (!mounted) return;
        setState(() {
          _processing = false;
          _error = error.message;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _processing = false;
          _error = 'Could not prepare this photo. Please choose another one.';
        });
      }
    }
  }

  String _imageFilename(String name) =>
      name.contains('.') ? name : 'resident-id.jpg';

  void _notifyChanged() {
    final document = _document;
    final result = _initialResult;
    if (document == null || result == null) {
      widget.onChanged(null);
      return;
    }
    widget.onChanged(
      IdSubmissionReview(
        document: document,
        idNumber: _idNumber.text,
        name: _name.text,
        birthdate: _birthdate.text,
        address: _address.text,
        initialResult: result,
        registeredName: widget.registeredName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final review = _document == null || _initialResult == null
        ? null
        : IdSubmissionReview(
            document: _document!,
            idNumber: _idNumber.text,
            name: _name.text,
            birthdate: _birthdate.text,
            address: _address.text,
            initialResult: _initialResult!,
            registeredName: widget.registeredName,
          );
    final outsideArea =
        review?.correctionValidation.status ==
        IdVerificationCorrectionStatus.rejected;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _processing ? null : _capture,
          icon: const Icon(Icons.badge_outlined),
          label: Text(
            _document == null ? 'Capture or choose an ID photo' : 'Retake ID',
          ),
        ),
        if (_processing) ...[
          const SizedBox(height: EcoSpace.sm),
          const LinearProgressIndicator(),
          const SizedBox(height: EcoSpace.xs),
          const Text('Reading your ID on this device…'),
        ],
        if (_error != null) ...[
          const SizedBox(height: EcoSpace.sm),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        if (review != null) ...[
          const SizedBox(height: EcoSpace.md),
          Text(
            review.localResultStatus == IdVerificationStatus.verified
                ? 'Text looks clear. Barangay staff still make the final decision.'
                : 'Please review these fields. Unclear or corrected details will '
                      'be sent for staff review.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: EcoSpace.sm),
          TextField(
            controller: _name,
            onChanged: (_) => _notifyChanged(),
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name on ID'),
          ),
          TextField(
            controller: _idNumber,
            onChanged: (_) => _notifyChanged(),
            decoration: const InputDecoration(labelText: 'ID number'),
          ),
          TextField(
            controller: _birthdate,
            onChanged: (_) => _notifyChanged(),
            decoration: const InputDecoration(
              labelText: 'Birthdate on ID',
              hintText: 'For example, 12/03/1995',
            ),
          ),
          TextField(
            controller: _address,
            onChanged: (_) => _notifyChanged(),
            textCapitalization: TextCapitalization.words,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Address on ID'),
          ),
          if (outsideArea) ...[
            const SizedBox(height: EcoSpace.xs),
            const Text(
              'This ID is not registered to Batasan Hills.',
              style: TextStyle(color: Colors.red),
            ),
          ],
        ],
      ],
    );
  }
}
