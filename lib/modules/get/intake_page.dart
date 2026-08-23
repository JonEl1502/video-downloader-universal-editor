import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_text_styles.dart';
import 'intake_controller.dart';
import 'widgets/capture_note.dart';
import 'widgets/clipboard_prompt.dart';
import 'widgets/detected_card.dart';
import 'widgets/extractor_card.dart';
import 'widgets/gallery_toggle.dart';
import 'widgets/intake_card.dart';
import 'widgets/resolve_error_card.dart';
import 'widgets/source_grid.dart';

/// Intake tab — clipboard-first, one hero field.
class IntakePage extends StatelessWidget {
  const IntakePage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<IntakeController>();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Paste a link.\n'),
              TextSpan(
                text: "We'll pull the source file.",
                style: TextStyle(
                  color: AppColors.textPrimary.withValues(alpha: 0.42),
                ),
              ),
            ],
          ),
          style: AppTextStyles.hero,
        ),
        const SizedBox(height: 20),
        Obx(
          () => IntakeCard(
            controller: c.urlField,
            focusNode: c.urlFocus,
            hint: c.hint.value,
            isResolving: c.isResolving.value,
            onPaste: c.pasteFromClipboard,
            onFetch: c.resolve,
          ),
        ),
        Obx(() {
          final link = c.clipboardLink.value;
          if (link == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: ClipboardPrompt(
              link: link,
              onAccept: c.acceptClipboard,
              onDismiss: c.dismissClipboard,
            ),
          );
        }),
        Obx(() {
          final message = c.error.value;
          if (message == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 14),
            child: ResolveErrorCard(
              message: message,
              isExtractorGap: c.isExtractorGap.value,
              onDismiss: c.clearError,
            ),
          );
        }),
        Obx(() {
          final media = c.detected.value;
          final selected = c.selectedRendition;
          if (media == null || selected == null) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 14),
            child: DetectedCard(
              media: media,
              selected: selected,
              onSelect: c.selectRendition,
              downloadCta: c.downloadCta,
              onDownload: c.startDownload,
            ),
          );
        }),
        const SizedBox(height: 26),
        Text('SOURCES', style: AppTextStyles.sectionLabel),
        const SizedBox(height: 10),
        SourceGrid(sources: c.sources, onPick: c.pickSource),
        const SizedBox(height: 22),
        const CaptureNote(),
        const SizedBox(height: 10),
        Obx(
          () => ExtractorCard(
            version: c.ytdlpVersion.value,
            isUpdating: c.isUpdatingYtDlp.value,
            onUpdate: c.updateExtractors,
          ),
        ),
        const SizedBox(height: 10),
        Obx(
          () => GalleryToggle(
            value: c.autoSaveGallery,
            onToggle: c.toggleAutoSaveGallery,
          ),
        ),
      ],
    );
  }
}
