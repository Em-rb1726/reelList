import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../models/watchlist_entry.dart';
import '../services/image_data_service.dart';
import '../theme/app_colors.dart';

class AddEntrySheet extends StatefulWidget {
  const AddEntrySheet({super.key, this.initialTitle, this.imageDataService});

  final String? initialTitle;
  final ImageDataService? imageDataService;

  @override
  State<AddEntrySheet> createState() => _AddEntrySheetState();
}

class _AddEntrySheetState extends State<AddEntrySheet> {
  final _nameController = TextEditingController();
  final _yearController = TextEditingController();
  final _posterController = TextEditingController();
  String? _titleError;
  String? _yearError;
  String? _posterError;
  Object? _saveError;
  PickedImageData? _posterImage;
  Uint8List? _posterPreviewBytes;
  late final ImageDataService _imageDataService;
  bool _isPickingPoster = false;
  String _status = 'Want-to-Watch';
  String _category = 'Movie';

  @override
  void initState() {
    super.initState();
    _imageDataService = widget.imageDataService ?? ImageDataService();
    _nameController.text = widget.initialTitle?.trim() ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _yearController.dispose();
    _posterController.dispose();
    super.dispose();
  }

  Future<void> _pickPoster() async {
    if (_isPickingPoster) return;
    setState(() {
      _isPickingPoster = true;
      _saveError = null;
    });
    try {
      final image = await _imageDataService.pickImage();
      if (image == null || !mounted) return;
      setState(() {
        _posterImage = image;
        _posterPreviewBytes = image.bytes;
        _posterError = null;
      });
    } catch (error) {
      if (mounted) {
        if (error is ImageDataTooLargeException) {
          _showMessage(error.toString());
        } else {
          setState(() => _saveError = error);
          _showMessage('Could not pick a poster image: $error');
        }
      }
    } finally {
      if (mounted) setState(() => _isPickingPoster = false);
    }
  }

  void _save() {
    final name = _nameController.text.trim();
    final year = _yearController.text.trim();
    final parsedYear = year.isEmpty ? null : int.tryParse(year);
    final posterUrl = _posterController.text.trim();
    final posterUri = posterUrl.isEmpty ? null : Uri.tryParse(posterUrl);
    final titleError = name.isEmpty ? 'Title is required.' : null;
    final yearError =
        year.isNotEmpty &&
            (parsedYear == null || parsedYear < 1888 || parsedYear > 9999)
        ? 'Enter a valid year between 1888 and 9999.'
        : null;
    final posterError =
        _posterImage == null &&
            posterUrl.isNotEmpty &&
            (posterUri == null ||
                !{'http', 'https'}.contains(posterUri.scheme) ||
                posterUri.host.isEmpty)
        ? 'Enter a valid http or https poster URL.'
        : null;

    setState(() {
      _titleError = titleError;
      _yearError = yearError;
      _posterError = posterError;
      _saveError = null;
    });
    if (titleError != null || yearError != null || posterError != null) {
      return;
    }

    final entryId = 'entry-${DateTime.now().microsecondsSinceEpoch}';
    Navigator.pop(
      context,
      WatchlistEntry(
        entryId: entryId,
        catalogId: null,
        tmdbId: null,
        title: name,
        mediaType: _category,
        status: _status,
        posterUrl: posterUrl.isEmpty ? null : posterUrl,
        posterBase64: _posterImage?.base64,
        synopsis: null,
        releaseDate: parsedYear == null ? null : DateTime(parsedYear),
        isManual: true,
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottom),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textMuted,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Add Custom Entry',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _EntryField(
                controller: _nameController,
                label: 'Title',
                hint: 'Movie or series name',
                errorText: _titleError,
                onChanged: (_) {
                  if (_titleError != null) setState(() => _titleError = null);
                },
              ),
              const SizedBox(height: 8),
              _EntryField(
                controller: _yearController,
                label: 'Release year',
                hint: 'e.g. 2025',
                keyboardType: TextInputType.number,
                errorText: _yearError,
                onChanged: (_) {
                  if (_yearError != null) setState(() => _yearError = null);
                },
              ),
              const SizedBox(height: 8),
              _EntryField(
                controller: _posterController,
                label: 'Poster URL (optional)',
                hint: 'https://example.com/poster.jpg',
                keyboardType: TextInputType.url,
                errorText: _posterError,
                onChanged: (_) {
                  if (_posterError != null) {
                    setState(() => _posterError = null);
                  }
                },
              ),
              const SizedBox(height: 8),
              _PosterUploadCard(
                previewBytes: _posterPreviewBytes,
                isPicking: _isPickingPoster,
                enabled: true,
                onTap: _pickPoster,
              ),
              if (_saveError != null) ...[
                const SizedBox(height: 10),
                Text(
                  'Could not save entry: $_saveError',
                  style: const TextStyle(color: AppColors.accent, fontSize: 12),
                ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Media Type',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['Movie', 'Series'].map((value) {
                  return ChoiceChip(
                    label: Text(value),
                    selected: _category == value,
                    onSelected: (_) => setState(() => _category = value),
                    selectedColor: AppColors.accent,
                    backgroundColor: AppColors.surfaceRaised,
                    showCheckmark: false,
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              const Text(
                'Watchlist Status',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['Want-to-Watch', 'Watching', 'Completed'].map((
                  value,
                ) {
                  return ChoiceChip(
                    label: Text(value),
                    selected: _status == value,
                    onSelected: (_) => setState(() => _status = value),
                    selectedColor: AppColors.accent,
                    backgroundColor: AppColors.surfaceRaised,
                    showCheckmark: false,
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text('Save Entry'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PosterUploadCard extends StatelessWidget {
  const _PosterUploadCard({
    required this.previewBytes,
    required this.isPicking,
    required this.enabled,
    required this.onTap,
  });

  final Uint8List? previewBytes;
  final bool isPicking;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 54,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(7),
            ),
            clipBehavior: Clip.antiAlias,
            child: previewBytes == null
                ? const Icon(Icons.image_outlined, color: AppColors.textMuted)
                : Image.memory(previewBytes!, fit: BoxFit.cover),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Upload Poster Image',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  previewBytes == null
                      ? 'Pick an image from your device'
                      : 'Image selected',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: isPicking ? 'Selecting image' : 'Choose poster image',
            onPressed: enabled && !isPicking ? onTap : null,
            icon: isPicking
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.add_photo_alternate_outlined),
            color: AppColors.accent,
          ),
        ],
      ),
    );
  }
}

class _EntryField extends StatelessWidget {
  const _EntryField({
    required this.controller,
    required this.label,
    required this.hint,
    this.keyboardType,
    this.errorText,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final TextInputType? keyboardType;
  final String? errorText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          onChanged: onChanged,
          style: const TextStyle(color: AppColors.textPrimary),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: AppColors.textMuted),
            errorText: errorText,
            errorStyle: const TextStyle(color: AppColors.accent, fontSize: 11),
            filled: true,
            fillColor: AppColors.surfaceRaised,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ],
    );
  }
}
