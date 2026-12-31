import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../analytics_page.dart';
import '../design.dart';

class WebAnalyticsPage extends StatelessWidget {
  const WebAnalyticsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return AnalyticsPage(
      headerBuilder:
          ({
            required registration,
            required onRegistrationChanged,
            required onRefresh,
            required onExport,
          }) => Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (Navigator.canPop(context)) const BackButton(),
                  Flexible(
                    child: Text(
                      'Screening trends',
                      style: context.palette.header,
                    ),
                  ),
                ],
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  IconButton(
                    tooltip: 'Refresh analytics',
                    icon: const Icon(Icons.refresh),
                    onPressed: onRefresh,
                  ),
                  TextButton.icon(
                    onPressed: onRefresh == null
                        ? null
                        : () => _editRegistration(
                            context,
                            registration,
                            onRegistrationChanged,
                          ),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(
                      registration.isEmpty
                          ? 'Dental registration'
                          : 'Registration · $registration',
                    ),
                  ),
                  if (onExport != null)
                    ReportAction(
                      label: 'Export report',
                      icon: Icons.picture_as_pdf_outlined,
                      onPressed: onExport,
                    ),
                ],
              ),
            ],
          ),
    );
  }

  Future<void> _editRegistration(
    BuildContext context,
    String registration,
    ValueChanged<String> onChanged,
  ) async {
    var value = registration;
    final result = await showClinicalDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Dental registration'),
        content: TextFormField(
          initialValue: registration,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Registration number'),
          onChanged: (text) => value = text,
          onFieldSubmitted: (text) => Navigator.pop(context, text.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, value.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == null || !context.mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pref_license_no', result);
    if (context.mounted) onChanged(result);
  }
}
