import 'package:flutter/material.dart';
import 'package:plinth_components/plinth_components.dart';
import '../l10n/app_localizations.dart';
import '../services/update_service.dart';
import '../update_check.dart';

/// "bClock 1.3.0 is available", with Download, Skip this version and close.
class UpdateNotice extends StatelessWidget {
  final AppUpdate update;

  const UpdateNotice({super.key, required this.update});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final service = UpdateService.instance;
    return PlinthAlert(
      color: context.plinth.primaryColor,
      title: l.updateAvailable(update.version),
      onClose: service.closeNotice,
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          PlinthButton(
            size: PlinthSize.xs,
            onPressed: service.download,
            child: Text(l.updateDownload),
          ),
          PlinthButton(
            size: PlinthSize.xs,
            variant: PlinthVariant.subtle,
            onPressed: service.skip,
            child: Text(l.updateSkip),
          ),
        ],
      ),
    );
  }
}
