import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'design.dart';

Future<bool> confirmScreeningConsent(
  BuildContext context, {
  bool portrait = false,
}) async {
  final prefs = await SharedPreferences.getInstance();
  if (!context.mounted) return false;
  if (!(prefs.getBool('pref_require_consent') ?? false)) return true;
  bool informed = false;
  bool photoConsent = false;

  final result = await showClinicalDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setDialogState) {
        return AlertDialog(
          scrollable: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          backgroundColor: context.palette.paper,
          title: Row(
            children: [
              Icon(
                Icons.assignment_turned_in_outlined,
                color: context.palette.brand,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Confirm patient consent',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: context.palette.ink,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                portrait
                    ? 'Confirm consent before selecting or uploading a patient photo.'
                    : 'Confirm consent before saving the case and starting image analysis.',
                style: TextStyle(fontSize: 12.5, color: context.palette.ink),
              ),
              const SizedBox(height: 16),
              CheckboxListTile(
                title: Text(
                  'I explained the purpose of the photograph and how it will be used.',
                  style: TextStyle(fontSize: 12, color: context.palette.ink),
                ),
                value: informed,
                activeColor: context.palette.brand,
                onChanged: (val) =>
                    setDialogState(() => informed = val ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
              CheckboxListTile(
                title: Text(
                  portrait
                      ? 'The patient agreed to storing their profile photograph.'
                      : 'The patient agreed to clinical photography and AI-assisted screening.',
                  style: TextStyle(fontSize: 12, color: context.palette.ink),
                ),
                value: photoConsent,
                activeColor: context.palette.brand,
                onChanged: (val) =>
                    setDialogState(() => photoConsent = val ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'Cancel',
                style: TextStyle(color: context.palette.secondary),
              ),
            ),
            TextButton(
              onPressed: (informed && photoConsent)
                  ? () => Navigator.pop(ctx, true)
                  : null,
              child: Text(
                'Continue',
                style: TextStyle(
                  color: (informed && photoConsent)
                      ? context.palette.brand
                      : context.palette.secondary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
  return result ?? false;
}
