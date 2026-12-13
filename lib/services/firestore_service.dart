import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/watchlist_entry.dart';

abstract interface class WatchlistStore {
  Stream<List<WatchlistEntry>> watchlistEntries();

  Stream<List<WatchlistEntry>> watchHistory();

  Future<List<WatchlistEntry>> findEntriesByTmdbIds(Iterable<String> tmdbIds);

  Future<void> saveEntry(WatchlistEntry entry);

  Future<void> updateEntry(WatchlistEntry entry, {DateTime? completedAt});

  Future<void> deleteEntry(String entryId);

  Future<WatchlistEntry> addWatchHistory(WatchlistEntry entry);

  Future<WatchlistEntry> logWatchHistory(
    WatchlistEntry entry, {
    required bool updateWatchlistEntry,
  });

  Future<void> deleteWatchHistory(String entryId);
}

class FirestoreService implements WatchlistStore {
  FirestoreService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  static const _watchlistCollection = 'watchlist_entries';
  static const _historyCollection = 'watch_history';

  final FirebaseFirestore _firestore;

  String get _currentUserId {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('A signed-in user is required to access saved data.');
    }
    return user.uid;
  }

  CollectionReference<Map<String, dynamic>> get _watchlist => _firestore
      .collection('users')
      .doc(_currentUserId)
      .collection(_watchlistCollection);

  CollectionReference<Map<String, dynamic>> get _history => _firestore
      .collection('users')
      .doc(_currentUserId)
      .collection(_historyCollection);

  @override
  Stream<List<WatchlistEntry>> watchlistEntries() {
    return _watchlist.snapshots().map(_entriesFromSnapshot);
  }

  @override
  Future<List<WatchlistEntry>> findEntriesByTmdbIds(
    Iterable<String> tmdbIds,
  ) async {
    final ids = tmdbIds.toSet().where((id) => id.isNotEmpty).toList();
    final entries = <WatchlistEntry>[];
    for (var start = 0; start < ids.length; start += 30) {
      final batch = ids.skip(start).take(30).toList();
      final snapshot = await _watchlist.where('tmdb_id', whereIn: batch).get();
      entries.addAll(_entriesFromSnapshot(snapshot));
    }
    return entries;
  }

  Stream<List<WatchlistEntry>> manualEntries() {
    return _watchlist
        .where('is_manual', isEqualTo: true)
        .snapshots()
        .map(_entriesFromSnapshot);
  }

  Stream<List<WatchlistEntry>> watchRatingsAndReviews() {
    return watchlistEntries().map(
      (entries) => entries
          .where(
            (entry) =>
                entry.rating != null ||
                (entry.reviewNotes?.isNotEmpty ?? false),
          )
          .toList(),
    );
  }

  @override
  Stream<List<WatchlistEntry>> watchHistory() {
    return _history
        .orderBy('watched_date', descending: true)
        .snapshots()
        .map(_entriesFromSnapshot);
  }

  @override
  Future<void> saveEntry(WatchlistEntry entry) {
    _validateRating(entry.rating);
    final data = entry.toMap();
    if (entry.createdAt == null) {
      data['created_at'] = FieldValue.serverTimestamp();
    }
    data['updated_at'] = FieldValue.serverTimestamp();
    return _watchlist.doc(entry.entryId).set(data, SetOptions(merge: true));
  }

  @override
  Future<void> updateEntry(WatchlistEntry entry, {DateTime? completedAt}) {
    _validateRating(entry.rating);
    final entryDocument = _watchlist.doc(entry.entryId);
    final entryData = entry.toMap();
    if (entry.createdAt == null) {
      entryData['created_at'] = FieldValue.serverTimestamp();
    }
    entryData['updated_at'] = FieldValue.serverTimestamp();
    if (completedAt == null) {
      return entryDocument.set(entryData, SetOptions(merge: true));
    }

    final historyDocument = _history.doc();
    final historyData = entry.toMap()
      ..['entry_id'] = historyDocument.id
      ..['watched_date'] = Timestamp.fromDate(completedAt)
      ..['completed_at'] = FieldValue.serverTimestamp()
      ..['poster_path'] = entry.posterUrl;
    final batch = _firestore.batch()
      ..set(entryDocument, entryData, SetOptions(merge: true))
      ..set(historyDocument, historyData, SetOptions(merge: true));
    return batch.commit();
  }

  Future<void> saveManualEntry(WatchlistEntry entry) {
    if (!entry.isManual) {
      throw ArgumentError.value(entry.isManual, 'isManual', 'Must be true.');
    }
    return saveEntry(entry);
  }

  @override
  Future<void> deleteEntry(String entryId) {
    return _watchlist.doc(entryId).delete();
  }

  Future<void> updateStatus(String entryId, String status) {
    return _watchlist.doc(entryId).set({
      'status': status,
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> saveRatingReview(
    String entryId, {
    double? rating,
    String? reviewNotes,
    bool? containsSpoilers,
    bool? isFavorite,
  }) {
    _validateRating(rating);
    final updates = <String, Object?>{};
    if (rating != null) updates['rating'] = rating;
    if (reviewNotes != null) updates['review_notes'] = reviewNotes;
    if (containsSpoilers != null) {
      updates['contains_spoilers'] = containsSpoilers;
    }
    if (isFavorite != null) updates['is_favorite'] = isFavorite;
    if (updates.isEmpty) {
      throw ArgumentError('Provide at least one rating or review field.');
    }
    updates['updated_at'] = FieldValue.serverTimestamp();
    return _watchlist.doc(entryId).set(updates, SetOptions(merge: true));
  }

  Future<void> deleteRatingReview(String entryId) {
    return _watchlist.doc(entryId).set({
      'rating': FieldValue.delete(),
      'review_notes': FieldValue.delete(),
      'contains_spoilers': FieldValue.delete(),
      'is_favorite': FieldValue.delete(),
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<WatchlistEntry> addWatchHistory(WatchlistEntry entry) async {
    _validateRating(entry.rating);
    if (entry.watchedDate == null) {
      throw ArgumentError.value(
        entry.watchedDate,
        'watchedDate',
        'A watch-history entry must have a watched date.',
      );
    }

    final document = _history.doc();
    final data = entry.toMap()..['entry_id'] = document.id;
    await document.set(data, SetOptions(merge: true));
    return WatchlistEntry.fromMap(data);
  }

  @override
  Future<WatchlistEntry> logWatchHistory(
    WatchlistEntry entry, {
    required bool updateWatchlistEntry,
  }) async {
    _validateRating(entry.rating);
    if (entry.watchedDate == null) {
      throw ArgumentError.value(
        entry.watchedDate,
        'watchedDate',
        'A watch-history entry must have a watched date.',
      );
    }

    final historyDocument = _history.doc();
    final historyData = entry.toMap()
      ..['entry_id'] = historyDocument.id
      ..['completed_at'] = FieldValue.serverTimestamp()
      ..['poster_path'] = entry.posterUrl;
    final batch = _firestore.batch()
      ..set(historyDocument, historyData, SetOptions(merge: true));
    if (updateWatchlistEntry) {
      final watchlistData = entry.toMap()..['status'] = 'Completed';
      if (entry.createdAt == null) {
        watchlistData['created_at'] = FieldValue.serverTimestamp();
      }
      watchlistData['updated_at'] = FieldValue.serverTimestamp();
      batch.set(
        _watchlist.doc(entry.entryId),
        watchlistData,
        SetOptions(merge: true),
      );
    }
    await batch.commit();
    return WatchlistEntry.fromMap(historyData);
  }

  Future<void> updateWatchHistory(WatchlistEntry entry) {
    _validateRating(entry.rating);
    if (entry.watchedDate == null) {
      throw ArgumentError.value(
        entry.watchedDate,
        'watchedDate',
        'A watch-history entry must have a watched date.',
      );
    }
    return _history
        .doc(entry.entryId)
        .set(entry.toMap(), SetOptions(merge: true));
  }

  @override
  Future<void> deleteWatchHistory(String entryId) {
    return _history.doc(entryId).delete();
  }

  Future<void> deleteUserData(String uid) async {
    if (uid.trim().isEmpty || uid.contains('/')) {
      throw ArgumentError.value(uid, 'uid', 'Must be a non-empty user ID.');
    }

    final userDocument = _firestore.collection('users').doc(uid);
    await _deleteCollectionInBatches(
      userDocument.collection(_watchlistCollection),
    );
    await _deleteCollectionInBatches(
      userDocument.collection(_historyCollection),
    );
    await userDocument.delete();
  }

  Future<void> _deleteCollectionInBatches(
    CollectionReference<Map<String, dynamic>> collection,
  ) async {
    while (true) {
      final snapshot = await collection.limit(450).get();
      if (snapshot.docs.isEmpty) return;

      final batch = _firestore.batch();
      for (final document in snapshot.docs) {
        batch.delete(document.reference);
      }
      await batch.commit();
    }
  }

  List<WatchlistEntry> _entriesFromSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    return snapshot.docs.map((document) {
      final data = document.data();
      data['entry_id'] = document.id;
      return WatchlistEntry.fromMap(data);
    }).toList();
  }

  void _validateRating(double? rating) {
    if (rating != null && (rating < 1 || rating > 10)) {
      throw ArgumentError.value(rating, 'rating', 'Must be between 1 and 10.');
    }
  }
}
