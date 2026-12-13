import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../models/watchlist_entry.dart';
import '../services/firestore_service.dart';
import '../services/image_data_service.dart';
import '../theme/app_colors.dart';

class EditEntryOutcome {
  const EditEntryOutcome({required this.title, required this.wasDeleted});

  final String title;
  final bool wasDeleted;
}

class EditEntrySheet extends StatefulWidget {
  const EditEntrySheet({
    super.key,
    required this.entry,
    required this.watchlistStore,
    this.imageDataService,
  });

  final WatchlistEntry entry;
  final WatchlistStore watchlistStore;
  final ImageDataService? imageDataService;

  @override
  State<EditEntrySheet> createState() => _EditEntrySheetState();
}

class _EditEntrySheetState extends State<EditEntrySheet> {
  static const _statuses = ['Want-to-Watch', 'Watching', 'Completed', 'Owned'];

  late final TextEditingController _titleController;
  late final TextEditingController _yearController;
  late final ImageDataService _imageDataService;
  late String _status;
  late String _mediaType;
  PickedImageData? _posterImage;
  Uint8List? _posterPreviewBytes;
  String? _titleError;
  String? _yearError;
  Object? _saveError;
  bool _isSaving = false;
  bool _isPickingPoster = false;

  @override
  void initState() {
    super.initState();
    _imageDataService = widget.imageDataService ?? ImageDataService();
    _titleController = TextEditingController(text: widget.entry.title);
    _yearController = TextEditingController(
      text: widget.entry.releaseDate?.year.toString() ?? '',
    );
    _status = _normalizedStatus(widget.entry.status);
    _mediaType = widget.entry.mediaType.toLowerCase() == 'series'
        ? 'Series'
        : 'Movie';
  }

  @override
  void dispose() {
    _titleController.dispose();
    _yearController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    final yearText = _yearController.text.trim();
    final year = yearText.isEmpty ? null : int.tryParse(yearText);
    final titleError = title.isEmpty ? 'Title is required.' : null;
    final yearError =
        yearText.isNotEmpty && (year == null || year < 1888 || year > 9999)
        ? 'Enter a valid year between 1888 and 9999.'
        : null;
    setState(() {
      _titleError = titleError;
      _yearError = yearError;
      _saveError = null;
    });
    if (titleError != null || yearError != null) return;

    final previousStatus = _normalizedStatus(widget.entry.status);
    setState(() => _isSaving = true);
    var saved = false;
    try {
      var posterUrl = widget.entry.posterUrl;
      final posterBase64 = _posterImage?.base64 ?? widget.entry.posterBase64;
      final updatedEntry = _updatedEntry(title, year, posterUrl, posterBase64);
      await widget.watchlistStore.updateEntry(
        updatedEntry,
        completedAt: _status == 'Completed' && previousStatus != 'Completed'
            ? DateTime.now()
            : null,
      );
      saved = true;
    } catch (error) {
      if (mounted) setState(() => _saveError = error);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
    if (saved && mounted) {
      Navigator.pop(context, EditEntryOutcome(title: title, wasDeleted: false));
    }
  }

  Future<void> _pickPoster() async {
    if (_isPickingPoster || _isSaving) return;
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

  WatchlistEntry _updatedEntry(
    String title,
    int? year,
    String? posterUrl,
    String? posterBase64,
  ) {
    final currentYear = widget.entry.releaseDate?.year;
    final releaseDate = year == null
        ? null
        : year == currentYear
        ? widget.entry.releaseDate ?? DateTime(year)
        : DateTime(year);
    return WatchlistEntry(
      entryId: widget.entry.entryId,
      catalogId: widget.entry.catalogId,
      tmdbId: widget.entry.tmdbId,
      title: title,
      mediaType: widget.entry.isManual ? _mediaType : widget.entry.mediaType,
      status: _status,
      posterUrl: posterUrl,
      posterBase64: posterBase64,
      synopsis: widget.entry.synopsis,
      releaseDate: releaseDate,
      isManual: widget.entry.isManual,
      backdropUrl: widget.entry.backdropUrl,
      runtimeMinutes: widget.entry.runtimeMinutes,
      director: widget.entry.director,
      tmdbRating: widget.entry.tmdbRating,
      rating: widget.entry.rating,
      reviewNotes: widget.entry.reviewNotes,
      isRewatch: widget.entry.isRewatch,
      containsSpoilers: widget.entry.containsSpoilers,
      watchedDate: _status == 'Completed'
          ? widget.entry.watchedDate ?? DateTime.now()
          : widget.entry.watchedDate,
      isFavorite: widget.entry.isFavorite,
      screeningFormat: widget.entry.screeningFormat,
      venue: widget.entry.venue,
      createdAt: widget.entry.createdAt,
      tags: widget.entry.tags,
      reminderEnabled: widget.entry.reminderEnabled,
      reminderDate: widget.entry.reminderDate,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceLow,
        title: const Text(
          'Remove from Watchlist?',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        content: Text(
          'Remove "${widget.entry.title}" from your watchlist?',
          style: const TextStyle(color: AppColors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.accent),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    var deleted = false;
    try {
      await widget.watchlistStore.deleteEntry(widget.entry.entryId);
      deleted = true;
    } catch (error) {
      if (mounted) setState(() => _saveError = error);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
    if (deleted && mounted) {
      Navigator.pop(
        context,
        EditEntryOutcome(title: widget.entry.title, wasDeleted: true),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Container(
      color: AppColors.surfaceLow,
      child: SafeArea(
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
                const SizedBox(height: 18),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Edit Entry',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close edit entry',
                      onPressed: _isSaving
                          ? null
                          : () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: AppColors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const _FieldLabel('Watch Status'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    for (final status in _statuses)
                      ChoiceChip(
                        label: Text(status),
                        selected: _status == status,
                        onSelected: _isSaving
                            ? null
                            : (_) => setState(() => _status = status),
                        selectedColor: AppColors.accent,
                        backgroundColor: AppColors.surface,
                        showCheckmark: false,
                        labelStyle: TextStyle(
                          color: _status == status
                              ? AppColors.background
                              : AppColors.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 17),
                const _FieldLabel('Title'),
                const SizedBox(height: 7),
                TextField(
                  controller: _titleController,
                  enabled: !_isSaving,
                  onChanged: (_) {
                    if (_titleError != null) {
                      setState(() => _titleError = null);
                    }
                  },
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _fieldDecoration('Title', errorText: _titleError),
                ),
                const SizedBox(height: 14),
                const _FieldLabel('Release Year'),
                const SizedBox(height: 7),
                TextField(
                  controller: _yearController,
                  enabled: !_isSaving,
                  keyboardType: TextInputType.number,
                  onChanged: (_) {
                    if (_yearError != null) {
                      setState(() => _yearError = null);
                    }
                  },
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: _fieldDecoration(
                    'e.g. 2025',
                    errorText: _yearError,
                  ),
                ),
                if (widget.entry.isManual) ...[
                  const SizedBox(height: 17),
                  const _FieldLabel('Media Type'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final type in const ['Movie', 'Series'])
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: type == 'Movie' ? 8 : 0,
                            ),
                            child: _MediaTypeButton(
                              label: type,
                              selected: _mediaType == type,
                              enabled: !_isSaving,
                              onTap: () => setState(() => _mediaType = type),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _EditPosterUploadCard(
                    previewBytes: _posterPreviewBytes,
                    existingPosterUrl: widget.entry.posterUrl,
                    existingPosterBase64: widget.entry.posterBase64,
                    isPicking: _isPickingPoster,
                    enabled: !_isSaving,
                    onTap: _pickPoster,
                  ),
                ],
                if (_saveError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Could not save changes: $_saveError',
                    style: const TextStyle(
                      color: AppColors.accent,
                      fontSize: 11,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _isSaving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.background,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: AppColors.background,
                              strokeWidth: 2,
                            ),
                          )
                        : const Text('Save Changes'),
                  ),
                ),
                const SizedBox(height: 9),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isSaving ? null : _confirmDelete,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Remove from Watchlist'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.accent,
                      side: BorderSide(
                        color: AppColors.accent.withValues(alpha: 0.5),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint, {String? errorText}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.textMuted),
      errorText: errorText,
      errorStyle: const TextStyle(color: AppColors.accent, fontSize: 11),
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: BorderSide.none,
      ),
    );
  }
}

class _EditPosterUploadCard extends StatelessWidget {
  const _EditPosterUploadCard({
    required this.previewBytes,
    required this.existingPosterUrl,
    required this.existingPosterBase64,
    required this.isPicking,
    required this.enabled,
    required this.onTap,
  });

  final Uint8List? previewBytes;
  final String? existingPosterUrl;
  final String? existingPosterBase64;
  final bool isPicking;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget image;
    if (previewBytes != null) {
      image = Image.memory(previewBytes!, fit: BoxFit.cover);
    } else if (existingPosterBase64?.isNotEmpty ?? false) {
      try {
        image = Image.memory(
          base64Decode(existingPosterBase64!),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => _existingPosterUrlImage(),
        );
      } on FormatException {
        image = _existingPosterUrlImage();
      }
    } else if (existingPosterUrl != null && existingPosterUrl!.isNotEmpty) {
      image = _existingPosterUrlImage();
    } else {
      image = const Icon(Icons.image_outlined, color: AppColors.textMuted);
    }
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 54,
            decoration: BoxDecoration(
              color: AppColors.surfaceLow,
              borderRadius: BorderRadius.circular(7),
            ),
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            child: image,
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
                  previewBytes != null
                      ? 'New poster selected'
                      : 'Choose a replacement image',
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

  Widget _existingPosterUrlImage() {
    if (existingPosterUrl == null || existingPosterUrl!.isEmpty) {
      return const Icon(Icons.image_outlined, color: AppColors.textMuted);
    }
    return Image.network(
      existingPosterUrl!,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) =>
          const Icon(Icons.image_outlined, color: AppColors.textMuted),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _MediaTypeButton extends StatelessWidget {
  const _MediaTypeButton({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: enabled ? onTap : null,
      style: OutlinedButton.styleFrom(
        foregroundColor: selected ? AppColors.background : AppColors.textMuted,
        backgroundColor: selected ? AppColors.accent : AppColors.surface,
        side: BorderSide(color: selected ? AppColors.accent : Colors.white12),
      ),
      child: Text(label),
    );
  }
}

String _normalizedStatus(String status) {
  return switch (status.toLowerCase()) {
    'want to watch' || 'want-to-watch' => 'Want-to-Watch',
    'streaming' || 'watching' => 'Watching',
    'completed' => 'Completed',
    'owned' => 'Owned',
    _ => 'Want-to-Watch',
  };
}
