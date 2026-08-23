import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../../app/controllers/session_controller.dart';
import '../../app/widgets/app_notice.dart';
import '../../core/services/clipboard_service.dart';
import '../../core/services/download_service.dart';
import '../../core/services/media_service.dart';
import '../../core/services/resolver_service.dart';
import '../../core/services/ytdlp_service.dart';
import '../../core/utils/error_text.dart';
import '../../data/models/detected_media.dart';
import '../../data/models/media_rendition.dart';
import '../../data/models/source_def.dart';
import '../shell/shell_controller.dart';

/// Intake: get a link in, resolve it, start the transfer.
class IntakeController extends GetxController {
  final MediaService _media = MediaService();
  final ClipboardService _clipboard = ClipboardService();
  final ResolverService _resolver = ResolverService();
  final YtDlpService _ytdlp = YtDlpService();
  final DownloadService _downloads = Get.find<DownloadService>();
  final SessionController _session = Get.find<SessionController>();
  final ShellController _shell = Get.find<ShellController>();

  final TextEditingController urlField = TextEditingController();
  final FocusNode urlFocus = FocusNode();

  /// Null until a link resolves; drives the detected card.
  final Rxn<DetectedMedia> detected = Rxn<DetectedMedia>();

  final RxBool isResolving = false.obs;

  /// Why the last attempt failed, shown in place of the detected card.
  final RxnString error = RxnString();

  /// True when the failure was "this needs an extractor" rather than a bad
  /// link — worth a different tone.
  final RxBool isExtractorGap = false.obs;

  /// A link sitting on the clipboard that we have not offered yet.
  final RxnString clipboardLink = RxnString();

  /// Placeholder in the field, swapped when a source tile is tapped.
  final RxString hint = 'instagram.com/reel/…'.obs;

  /// Which rendition is selected, by label.
  final RxnString selectedLabel = RxnString();

  @override
  void onInit() {
    super.onInit();
    checkClipboard();
  }

  List<SourceDef> get sources => _media.sources;

  /// yt-dlp's version, once it has been asked for. Left null until then —
  /// reading it starts the runtime, which is not something to do to someone
  /// who just opened a tab.
  final RxnString ytdlpVersion = RxnString();
  final RxBool isUpdatingYtDlp = false.obs;

  /// Pull a newer yt-dlp, then report what we ended up on.
  Future<void> updateExtractors() async {
    if (isUpdatingYtDlp.value) return;
    isUpdatingYtDlp.value = true;
    try {
      final error = await _ytdlp.update();
      final version = await _ytdlp.version();
      ytdlpVersion.value = version?.youtubeDlVersion;
      AppNotice.show(
        error ?? 'Extractors updated to ${ytdlpVersion.value ?? 'latest'}.',
        isError: error != null,
      );
    } finally {
      isUpdatingYtDlp.value = false;
    }
  }

  /// Whether finished downloads are copied into the camera roll.
  bool get autoSaveGallery => _session.autoSaveGallery.value;

  void toggleAutoSaveGallery() => _session.toggleAutoSaveGallery();

  /// The renditions offered for the resolved link.
  List<MediaRendition> get renditions => detected.value?.renditions ?? const [];

  MediaRendition? get selectedRendition {
    final media = detected.value;
    if (media == null) return null;
    final label = selectedLabel.value;
    return label == null ? media.renditions.first : media.renditionFor(label);
  }

  /// 'Download 1080p · no watermark' — downloads are never watermarked; only
  /// exported edits are, and only on the free tier.
  String get downloadCta {
    final rendition = selectedRendition;
    return rendition == null
        ? 'Download'
        : 'Download ${rendition.label} · no watermark';
  }

  String metaFor(MediaRendition rendition) =>
      detected.value?.metaFor(rendition) ?? '';

  // ---- Clipboard ----

  /// Look at the clipboard and, if it holds a link we have not offered,
  /// surface it. Called on launch, on resume, and when the tab appears.
  Future<void> checkClipboard() async {
    final link = await _clipboard.readNewLink();
    if (link == null) return;
    if (link == urlField.text.trim()) return;
    clipboardLink.value = link;
  }

  /// Take the offered link and resolve it straight away.
  Future<void> acceptClipboard() async {
    final link = clipboardLink.value;
    if (link == null) return;
    await _clipboard.markSeen(link);
    clipboardLink.value = null;
    urlField.text = link;
    await resolve();
  }

  Future<void> dismissClipboard() async {
    final link = clipboardLink.value;
    if (link != null) await _clipboard.markSeen(link);
    clipboardLink.value = null;
  }

  /// The explicit button: read the clipboard whether or not it is new.
  Future<void> pasteFromClipboard() async {
    final link = await _clipboard.readLink();
    if (link == null) {
      AppNotice.show('No link on the clipboard.');
      return;
    }
    clipboardLink.value = null;
    urlField.text = link;
    await resolve();
  }

  // ---- Resolve ----

  Future<void> resolve() async {
    final input = urlField.text.trim();
    if (input.isEmpty) {
      urlFocus.requestFocus();
      return;
    }

    urlFocus.unfocus();
    isResolving.value = true;
    error.value = null;
    isExtractorGap.value = false;
    detected.value = null;

    try {
      final media = await _resolver.resolve(input);
      detected.value = media;
      // Honour the saved preference when this link happens to offer it.
      final preferred = _session.quality.value;
      selectedLabel.value = media.renditions.any((r) => r.label == preferred)
          ? preferred
          : media.renditions.first.label;
    } on ResolverException catch (e) {
      error.value = e.message;
      isExtractorGap.value = e.isExtractorGap;
    } catch (e) {
      // Whatever went wrong, the user gets told. A silent no-op after tapping
      // Fetch is the one outcome that is never acceptable here.
      error.value = ErrorText.humanize(
        e,
        fallback: 'Something went wrong reading that link.',
      );
    } finally {
      isResolving.value = false;
    }
  }

  void selectRendition(MediaRendition rendition) {
    selectedLabel.value = rendition.label;
    _session.setQuality(rendition.label);
  }

  /// Tapping a source tile tells the field what a link from there looks like.
  void pickSource(SourceDef source) {
    hint.value = source.sampleUrl;
    urlFocus.requestFocus();
  }

  // ---- Start ----

  Future<void> startDownload() async {
    final media = detected.value;
    final rendition = selectedRendition;
    if (media == null || rendition == null) return;

    await _downloads.enqueue(media, rendition);

    detected.value = null;
    selectedLabel.value = null;
    error.value = null;
    urlField.clear();
    _shell.showQueue();
  }

  void clearError() {
    error.value = null;
    isExtractorGap.value = false;
  }

  @override
  void onClose() {
    urlField.dispose();
    urlFocus.dispose();
    super.onClose();
  }
}
