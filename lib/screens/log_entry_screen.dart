import 'package:material_ui/material_ui.dart';

import '../models/watchlist_entry.dart';
import '../services/firestore_service.dart';
import '../theme/app_colors.dart';
import '../widgets/poster.dart';

class LogEntryScreen extends StatefulWidget {
  const LogEntryScreen({
    super.key,
    required this.watchlistStore,
    this.initialEntry,
  });

  final WatchlistStore watchlistStore;
  final WatchlistEntry? initialEntry;

  @override
  State<LogEntryScreen> createState() => _LogEntryScreenState();
}

class _LogEntryScreenState extends State<LogEntryScreen> {
  late final TextEditingController _reviewController;
  late final TextEditingController _venueController;
  late final TextEditingController _formatController;
  WatchlistEntry? _selectedEntry;
  bool _isFromWatchlist = false;
  DateTime _watchedDate = DateTime.now();
  double _rating = 8;
  bool _isRewatch = false;
  bool _isFavorite = false;
  bool _containsSpoilers = false;
  bool _isLoadingTitles = false;
  bool _isSaving = false;
  bool _draftKept = false;
  Object? _saveError;
  Object? _titlePickerError;

  @override
  void initState() {
    super.initState();
    _selectedEntry = widget.initialEntry;
    _isFromWatchlist = widget.initialEntry != null;
    _rating = widget.initialEntry?.rating ?? 8;
    _isRewatch = widget.initialEntry?.isRewatch ?? false;
    _isFavorite = widget.initialEntry?.isFavorite ?? false;
    _containsSpoilers = widget.initialEntry?.containsSpoilers ?? false;
    _watchedDate = widget.initialEntry?.watchedDate ?? DateTime.now();
    _reviewController = TextEditingController(
      text: widget.initialEntry?.reviewNotes ?? '',
    );
    _venueController = TextEditingController(
      text: widget.initialEntry?.venue ?? '',
    );
    _formatController = TextEditingController(
      text: widget.initialEntry?.screeningFormat ?? '',
    );
  }

  @override
  void dispose() {
    _reviewController.dispose();
    _venueController.dispose();
    _formatController.dispose();
    super.dispose();
  }

  Future<void> _chooseTitle() async {
    setState(() {
      _isLoadingTitles = true;
      _titlePickerError = null;
    });
    try {
      final entries = await widget.watchlistStore.watchlistEntries().first;
      if (!mounted) return;
      setState(() => _isLoadingTitles = false);
      final selection = await showDialog<_TitleSelection>(
        context: context,
        builder: (pickerContext) => Dialog(
          backgroundColor: AppColors.surfaceLow,
          child: _TitlePickerSheet(
            entries: entries,
            onChoose: (entry) => Navigator.pop(
              pickerContext,
              _TitleSelection(entry: entry, fromWatchlist: true),
            ),
            onAddCustom: () =>
                Navigator.pop(pickerContext, const _TitleSelection.addCustom()),
          ),
        ),
      );
      if (selection == null || !mounted) return;
      var selectedEntry = selection.entry;
      var fromWatchlist = selection.fromWatchlist;
      if (selection.addCustomTitle) {
        selectedEntry = await showDialog<WatchlistEntry>(
          context: context,
          builder: (context) => const _CustomTitleDialog(),
        );
        fromWatchlist = false;
      }
      final chosenEntry = selectedEntry;
      if (chosenEntry != null && mounted) {
        setState(() {
          _selectedEntry = chosenEntry;
          _isFromWatchlist = fromWatchlist;
          _rating = chosenEntry.rating ?? 8;
          _isRewatch = chosenEntry.isRewatch;
          _isFavorite = chosenEntry.isFavorite;
          _containsSpoilers = chosenEntry.containsSpoilers;
          _reviewController.text = chosenEntry.reviewNotes ?? '';
          _venueController.text = chosenEntry.venue ?? '';
          _formatController.text = chosenEntry.screeningFormat ?? '';
          _titlePickerError = null;
          _draftKept = false;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _titlePickerError = error);
    } finally {
      if (mounted) setState(() => _isLoadingTitles = false);
    }
  }

  Future<void> _selectWatchedDate() async {
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _watchedDate,
      firstDate: DateTime(1888),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            primary: AppColors.accent,
            surface: AppColors.surfaceLow,
          ),
        ),
        child: child!,
      ),
    );
    if (selectedDate != null) {
      setState(() {
        _watchedDate = selectedDate;
        _draftKept = false;
      });
    }
  }

  Future<void> _save() async {
    final entry = _selectedEntry;
    if (entry == null) {
      setState(() => _titlePickerError = 'Choose a title before saving.');
      return;
    }
    setState(() {
      _isSaving = true;
      _saveError = null;
    });
    final loggedEntry = WatchlistEntry(
      entryId: entry.entryId,
      catalogId: entry.catalogId,
      tmdbId: entry.tmdbId,
      title: entry.title,
      mediaType: entry.mediaType,
      status: 'Watched',
      posterUrl: entry.posterUrl,
      posterBase64: entry.posterBase64,
      synopsis: entry.synopsis,
      releaseDate: entry.releaseDate,
      isManual: entry.isManual,
      backdropUrl: entry.backdropUrl,
      runtimeMinutes: entry.runtimeMinutes,
      director: entry.director,
      tmdbRating: entry.tmdbRating,
      rating: _rating,
      reviewNotes: _reviewController.text.trim().isEmpty
          ? null
          : _reviewController.text.trim(),
      isRewatch: _isRewatch,
      containsSpoilers: _containsSpoilers,
      watchedDate: _watchedDate,
      isFavorite: _isFavorite,
      screeningFormat: _formatController.text.trim().isEmpty
          ? null
          : _formatController.text.trim(),
      venue: _venueController.text.trim().isEmpty
          ? null
          : _venueController.text.trim(),
      createdAt: entry.createdAt,
      tags: entry.tags,
      reminderEnabled: entry.reminderEnabled,
      reminderDate: entry.reminderDate,
    );
    try {
      await widget.watchlistStore.logWatchHistory(
        loggedEntry,
        updateWatchlistEntry: _isFromWatchlist,
      );
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _saveError = error);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _keepDraft() {
    setState(() {
      _draftKept = true;
      _saveError = null;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'Draft stays on this screen and will not appear in History until saved.',
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceLow,
      body: SafeArea(
        child: Column(
          children: [
            _buildAppBar(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSelectedTitleCard(),
                    if (_titlePickerError != null) ...[
                      const SizedBox(height: 10),
                      _ErrorMessage(error: _titlePickerError!),
                    ],
                    const SizedBox(height: 13),
                    _buildWatchTypeToggle(),
                    const SizedBox(height: 13),
                    _buildRatingCard(),
                    const SizedBox(height: 13),
                    _buildReviewCard(),
                    if (_saveError != null) ...[
                      const SizedBox(height: 10),
                      _ErrorMessage(error: _saveError!),
                    ],
                    if (_draftKept) ...[
                      const SizedBox(height: 10),
                      const Text(
                        'Draft kept in this form. It has not been added to History.',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            _buildBottomActions(),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Close logger',
            onPressed: _isSaving ? null : () => Navigator.pop(context),
            icon: const Icon(Icons.close, color: AppColors.textPrimary),
          ),
          const Expanded(
            child: Text(
              'Log Entry - Rating',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            onPressed: _isSaving ? null : _save,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.accent,
              textStyle: const TextStyle(fontWeight: FontWeight.w700),
            ),
            child: Text(_isSaving ? 'Saving...' : 'Save'),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedTitleCard() {
    final entry = _selectedEntry;
    return _DesignCard(
      child: Row(
        children: [
          if (entry == null)
            Container(
              width: 58,
              height: 82,
              decoration: BoxDecoration(
                color: AppColors.surfaceLow,
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.movie_outlined,
                color: AppColors.textMuted,
              ),
            )
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                width: 58,
                height: 82,
                child: PosterImage(
                  url: entry.posterUrl ?? '',
                  title: entry.title,
                  base64Data: entry.posterBase64,
                ),
              ),
            ),
          const SizedBox(width: 11),
          Expanded(
            child: entry == null
                ? const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'No title selected',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Choose from your watchlist or add a custom title.',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10,
                          height: 1.3,
                        ),
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _entrySubtitle(entry),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 5,
                        children: [
                          _SmallTag(label: entry.mediaType.toUpperCase()),
                          if (_formatController.text.trim().isNotEmpty)
                            _SmallTag(label: _formatController.text.trim()),
                        ],
                      ),
                    ],
                  ),
          ),
          const SizedBox(width: 4),
          TextButton(
            onPressed: _isSaving || _isLoadingTitles ? null : _chooseTitle,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.accent,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: _isLoadingTitles
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      color: AppColors.accent,
                      strokeWidth: 2,
                    ),
                  )
                : const Text('Change'),
          ),
        ],
      ),
    );
  }

  Widget _buildWatchTypeToggle() {
    return _DesignCard(
      padding: const EdgeInsets.all(5),
      child: Row(
        children: [
          Expanded(
            child: _WatchTypeSegment(
              label: 'First Time',
              icon: Icons.play_circle_outline,
              selected: !_isRewatch,
              onTap: _isSaving
                  ? null
                  : () => setState(() {
                      _isRewatch = false;
                      _draftKept = false;
                    }),
            ),
          ),
          Expanded(
            child: _WatchTypeSegment(
              label: 'Re-watch',
              icon: Icons.replay,
              selected: _isRewatch,
              onTap: _isSaving
                  ? null
                  : () => setState(() {
                      _isRewatch = true;
                      _draftKept = false;
                    }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRatingCard() {
    return _DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'FILM IMPRESSION',
                      style: TextStyle(
                        color: AppColors.accent,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Rating',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: _isSaving
                    ? null
                    : () => setState(() {
                        _isFavorite = !_isFavorite;
                        _draftKept = false;
                      }),
                icon: Icon(
                  _isFavorite ? Icons.favorite : Icons.favorite_border,
                  color: AppColors.accent,
                  size: 17,
                ),
                label: Text(_isFavorite ? 'Favorite' : 'Favorite'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  side: BorderSide(
                    color: AppColors.accent.withValues(alpha: 0.45),
                  ),
                  backgroundColor: _isFavorite
                      ? AppColors.accent.withValues(alpha: 0.12)
                      : Colors.transparent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _rating.toStringAsFixed(1),
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 42,
                  height: 1,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(left: 5, bottom: 5),
                child: Text(
                  '/ 10',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  _ratingLabel,
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var index = 1; index <= 5; index++)
                Icon(_starFor(index), color: AppColors.accent, size: 17),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 7,
            children: [
              for (final score in const [
                5.0,
                6.0,
                7.0,
                8.0,
                8.5,
                9.0,
                9.5,
                10.0,
              ])
                ChoiceChip(
                  label: Text(_formatScore(score)),
                  selected: (_rating - score).abs() < 0.01,
                  onSelected: _isSaving
                      ? null
                      : (_) => setState(() {
                          _rating = score;
                          _draftKept = false;
                        }),
                  selectedColor: AppColors.accent,
                  backgroundColor: AppColors.surfaceLow,
                  showCheckmark: false,
                  labelStyle: TextStyle(
                    color: (_rating - score).abs() < 0.01
                        ? AppColors.background
                        : AppColors.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                  side: BorderSide(
                    color: (_rating - score).abs() < 0.01
                        ? AppColors.accent
                        : Colors.white.withValues(alpha: 0.07),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReviewCard() {
    return _DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Review & Notes',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Add your reactions, venue, or screening details.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 10),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reviewController,
            enabled: !_isSaving,
            minLines: 4,
            maxLines: 7,
            maxLength: 2000,
            onChanged: (_) => setState(() => _draftKept = false),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              height: 1.4,
            ),
            decoration: _fieldDecoration(
              'What did you think? How was the screening?',
            ),
            buildCounter:
                (
                  context, {
                  required currentLength,
                  required isFocused,
                  required maxLength,
                }) => Text(
                  '$currentLength / 2,000',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10,
                  ),
                ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _venueController,
            enabled: !_isSaving,
            onChanged: (_) => setState(() => _draftKept = false),
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
            decoration: _fieldDecoration('Screening venue (optional)'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _formatController,
            enabled: !_isSaving,
            onChanged: (_) => setState(() => _draftKept = false),
            style: const TextStyle(color: AppColors.textPrimary, fontSize: 12),
            decoration: _fieldDecoration('Format or platform (e.g. IMAX 70mm)'),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Watched ${_formatDate(_watchedDate)}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _isSaving ? null : _selectWatchedDate,
                icon: const Icon(Icons.calendar_today_outlined, size: 14),
                label: const Text('Change date'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.accent,
                  textStyle: const TextStyle(fontSize: 10),
                ),
              ),
              IconButton(
                tooltip: _containsSpoilers
                    ? 'Mark review spoiler-free'
                    : 'Mark review as containing spoilers',
                onPressed: _isSaving
                    ? null
                    : () => setState(() {
                        _containsSpoilers = !_containsSpoilers;
                        _draftKept = false;
                      }),
                icon: Icon(
                  _containsSpoilers
                      ? Icons.visibility_off
                      : Icons.visibility_outlined,
                  color: _containsSpoilers
                      ? AppColors.accent
                      : AppColors.textMuted,
                  size: 18,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActions() {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceLow,
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _isSaving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.background,
                padding: const EdgeInsets.symmetric(vertical: 13),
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
                  : const Text(
                      'Save to Watch History',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: _isSaving ? null : _keepDraft,
            style: TextButton.styleFrom(foregroundColor: AppColors.textMuted),
            child: const Text('Save as Draft'),
          ),
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 11),
    filled: true,
    fillColor: AppColors.surfaceLow,
    contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide.none,
    ),
  );

  String get _ratingLabel => switch (_rating) {
    >= 9.5 => 'MASTERPIECE',
    >= 9 => 'EXCELLENT',
    >= 8 => 'GREAT',
    >= 7 => 'GOOD',
    >= 6 => 'MIXED',
    _ => 'NEEDS WORK',
  };

  IconData _starFor(int index) {
    final starValue = index.toDouble();
    if (_rating / 2 >= starValue) return Icons.star_rounded;
    if (_rating / 2 >= starValue - 0.5) return Icons.star_half_rounded;
    return Icons.star_outline_rounded;
  }
}

class _TitleSelection {
  const _TitleSelection({required this.entry, required this.fromWatchlist})
    : addCustomTitle = false;

  const _TitleSelection.addCustom()
    : entry = null,
      fromWatchlist = false,
      addCustomTitle = true;

  final WatchlistEntry? entry;
  final bool fromWatchlist;
  final bool addCustomTitle;
}

class _TitlePickerSheet extends StatelessWidget {
  const _TitlePickerSheet({
    required this.entries,
    required this.onChoose,
    required this.onAddCustom,
  });

  final List<WatchlistEntry> entries;
  final ValueChanged<WatchlistEntry> onChoose;
  final VoidCallback onAddCustom;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.68,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Column(
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Choose a title',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close title picker',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: AppColors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Expanded(
                child: entries.isEmpty
                    ? const Center(
                        child: Text(
                          'Your watchlist is empty. Add a custom title to continue.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      )
                    : ListView.separated(
                        itemCount: entries.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 5),
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          return Material(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(11),
                            child: ListTile(
                              onTap: () => onChoose(entry),
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: SizedBox(
                                  width: 36,
                                  height: 50,
                                  child: PosterImage(
                                    url: entry.posterUrl ?? '',
                                    title: entry.title,
                                    base64Data: entry.posterBase64,
                                  ),
                                ),
                              ),
                              title: Text(
                                entry.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${entry.releaseDate?.year ?? '—'} · ${entry.mediaType}',
                                style: const TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 10,
                                ),
                              ),
                              trailing: const Icon(
                                Icons.chevron_right,
                                color: AppColors.textMuted,
                              ),
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onAddCustom,
                  icon: const Icon(Icons.add),
                  label: const Text("Can't find it? Add a custom title"),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.accent,
                    side: BorderSide(
                      color: AppColors.accent.withValues(alpha: 0.4),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 12),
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

class _CustomTitleDialog extends StatefulWidget {
  const _CustomTitleDialog();

  @override
  State<_CustomTitleDialog> createState() => _CustomTitleDialogState();
}

class _CustomTitleDialogState extends State<_CustomTitleDialog> {
  final _titleController = TextEditingController();
  final _yearController = TextEditingController();
  String _mediaType = 'Movie';
  String? _error;

  @override
  void dispose() {
    _titleController.dispose();
    _yearController.dispose();
    super.dispose();
  }

  void _submit() {
    final title = _titleController.text.trim();
    final yearText = _yearController.text.trim();
    final year = yearText.isEmpty ? null : int.tryParse(yearText);
    if (title.isEmpty) {
      setState(() => _error = 'Enter a title.');
      return;
    }
    if (yearText.isNotEmpty && (year == null || year < 1888 || year > 9999)) {
      setState(() => _error = 'Enter a valid release year.');
      return;
    }
    Navigator.pop(
      context,
      WatchlistEntry(
        entryId: 'custom-${DateTime.now().microsecondsSinceEpoch}',
        catalogId: null,
        tmdbId: null,
        title: title,
        mediaType: _mediaType,
        status: 'Want-to-Watch',
        posterUrl: null,
        synopsis: null,
        releaseDate: year == null ? null : DateTime(year),
        isManual: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surfaceLow,
      title: const Text(
        'Add a custom title',
        style: TextStyle(color: AppColors.textPrimary),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _titleController,
              onChanged: (_) => setState(() => _error = null),
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: _dialogDecoration('Title', _error),
            ),
            const SizedBox(height: 11),
            TextField(
              controller: _yearController,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() => _error = null),
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: _dialogDecoration('Release year (optional)'),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 7,
              children: [
                for (final type in const ['Movie', 'Series'])
                  ChoiceChip(
                    label: Text(type),
                    selected: _mediaType == type,
                    onSelected: (_) => setState(() => _mediaType = type),
                    selectedColor: AppColors.accent,
                    backgroundColor: AppColors.surface,
                    showCheckmark: false,
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.accent,
            foregroundColor: AppColors.background,
          ),
          child: const Text('Use Title'),
        ),
      ],
    );
  }
}

class _DesignCard extends StatelessWidget {
  const _DesignCard({
    required this.child,
    this.padding = const EdgeInsets.all(13),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: child,
    );
  }
}

class _WatchTypeSegment extends StatelessWidget {
  const _WatchTypeSegment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.accent : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? AppColors.background : AppColors.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected ? AppColors.background : AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmallTag extends StatelessWidget {
  const _SmallTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceLow,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.textMuted,
          fontSize: 8,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ErrorMessage extends StatelessWidget {
  const _ErrorMessage({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
      ),
      child: Text(
        'Could not continue: $error',
        style: const TextStyle(color: AppColors.accent, fontSize: 11),
      ),
    );
  }
}

InputDecoration _dialogDecoration(String hint, [String? error]) =>
    InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 12),
      errorText: error,
      filled: true,
      fillColor: AppColors.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide.none,
      ),
    );

String _entrySubtitle(WatchlistEntry entry) {
  final details = <String>[
    if (entry.releaseDate != null) '${entry.releaseDate!.year}',
    if (entry.director?.trim().isNotEmpty == true) entry.director!.trim(),
    if (entry.director?.trim().isNotEmpty != true &&
        entry.synopsis?.trim().isNotEmpty == true)
      entry.synopsis!.trim(),
    if (entry.mediaType.isNotEmpty) entry.mediaType,
  ];
  return details.isEmpty ? 'Title details' : details.join(' · ');
}

String _formatScore(double score) => score == score.roundToDouble()
    ? score.toInt().toString()
    : score.toString();

String _formatDate(DateTime date) => '${date.month}/${date.day}/${date.year}';
