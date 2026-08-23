/// The tool rail's six panels.
///
/// Every chip here maps to something the encoder can actually do, so what the
/// panel offers and what the export produces are the same list.
enum EditorTool { trim, text, image, layers, audio, look, speed, ratio }

/// What the transport plays.
enum PlayScope {
  /// The running order end to end, with every layer live over it.
  all,

  /// Only what is in hand, looped.
  selection,
}

class EditorPanel {
  const EditorPanel({
    required this.tool,
    required this.label,
    required this.title,
    required this.hint,
    required this.chips,
  });

  final EditorTool tool;

  /// Tool rail label.
  final String label;

  /// Panel heading.
  final String title;
  final String hint;

  /// Option labels; the controller decides what each one does.
  final List<String> chips;
}

const List<EditorPanel> kEditorPanels = [
  EditorPanel(
    tool: EditorTool.trim,
    label: 'Clips',
    title: 'Clips',
    hint: 'Hold a clip to pick it up, then cut, move or add to it.',
    chips: ['Cut', 'Merge', 'Reverse', 'Reset'],
  ),
  EditorPanel(
    tool: EditorTool.text,
    label: 'Text',
    title: 'Text',
    hint: 'Drag it anywhere on the canvas. Burned in at export.',
    chips: ['Use title', 'Clear'],
  ),
  EditorPanel(
    tool: EditorTool.image,
    label: 'Image',
    title: 'Image',
    hint: 'Drop in a logo, sticker or meme, then drag it into place.',
    chips: ['Add', 'Remove'],
  ),
  EditorPanel(
    tool: EditorTool.layers,
    label: 'Layers',
    title: 'Layers',
    hint: 'Split the canvas, or float a clip over it.',
    chips: [],
  ),
  EditorPanel(
    tool: EditorTool.audio,
    label: 'Audio',
    title: 'Audio',
    hint: 'Each source has its own level.',
    // The bar is the control; these are the two readings worth one tap.
    chips: ['Mute', 'Original'],
  ),
  EditorPanel(
    tool: EditorTool.look,
    label: 'Filter',
    title: 'Look',
    hint: 'Graded once, applied to the whole export.',
    chips: ['Neutral', 'Film 400', 'Punch', 'Mono'],
  ),
  EditorPanel(
    tool: EditorTool.speed,
    label: 'Speed',
    title: 'Speed',
    hint: 'Audio is pitch-corrected to match.',
    chips: ['0.5×', '1×', '1.5×', '2×'],
  ),
  EditorPanel(
    tool: EditorTool.ratio,
    label: 'Ratio',
    title: 'Canvas',
    hint: 'Fills the canvas and crops the overflow.',
    chips: ['9:16', '1:1', '4:5', '16:9'],
  ),
];

EditorPanel panelFor(EditorTool tool) =>
    kEditorPanels.firstWhere((p) => p.tool == tool);
