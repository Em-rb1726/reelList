import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';

class PickedImageData {
  const PickedImageData({required this.bytes, required this.base64});

  final Uint8List bytes;
  final String base64;
}

class ImageDataTooLargeException implements Exception {
  const ImageDataTooLargeException();

  @override
  String toString() =>
      'That image is too large to save. Choose a smaller image and try again.';
}

class ImageDataService {
  ImageDataService({this._firestore, this._auth, ImagePicker? imagePicker})
    : _imagePicker = imagePicker ?? ImagePicker();

  static const maxBase64Characters = 500000;

  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  final ImagePicker _imagePicker;

  FirebaseFirestore get _firestoreInstance =>
      _firestore ?? FirebaseFirestore.instance;
  FirebaseAuth get _firebaseAuth => _auth ?? FirebaseAuth.instance;

  Future<PickedImageData?> pickImage() async {
    final image = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 600,
      maxHeight: 900,
      imageQuality: 65,
    );
    if (image == null) return null;

    final bytes = await image.readAsBytes();
    final encoded = base64Encode(bytes);
    if (encoded.length > maxBase64Characters) {
      throw const ImageDataTooLargeException();
    }
    return PickedImageData(bytes: bytes, base64: encoded);
  }

  Future<void> saveProfilePhotoBase64(String uid, String photoBase64) async {
    _validatePathPart(uid, 'uid');
    final user = _firebaseAuth.currentUser;
    if (user == null || user.uid != uid) {
      throw StateError('The signed-in user does not match the profile owner.');
    }
    if (photoBase64.length > maxBase64Characters) {
      throw const ImageDataTooLargeException();
    }

    await _firestoreInstance.collection('users').doc(uid).set({
      'photoBase64': photoBase64,
    }, SetOptions(merge: true));
  }

  void _validatePathPart(String value, String name) {
    if (value.trim().isEmpty || value.contains('/')) {
      throw ArgumentError.value(value, name, 'Must be a non-empty path part.');
    }
  }
}
