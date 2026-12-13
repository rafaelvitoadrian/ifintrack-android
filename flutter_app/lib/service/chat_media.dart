import 'package:flutter/services.dart';

class ChatFile {
  final String name, mediaType;
  final Uint8List bytes;
  final String? cacheId;
  ChatFile(this.name, this.mediaType, this.bytes, {this.cacheId});
}

class ChatMedia {
  static const channel = MethodChannel('ifintract/chat_media');
  Future<Map<String, bool>> capabilities() async {
    try {
      final value = await channel.invokeMapMethod<String, bool>('capabilities');
      return value ?? {};
    } on MissingPluginException {
      return {};
    }
  }

  Future<ChatFile?> pick() async {
    final value = await channel.invokeMapMethod<String, dynamic>('pick');
    if (value == null) return null;
    return ChatFile(value['name'] as String, value['mediaType'] as String,
        value['bytes'] as Uint8List,
        cacheId: value['cacheId'] as String?);
  }

  Future<Uint8List> renderPage(int page, {String? cacheId}) async =>
      (await channel.invokeMethod<Uint8List>(
          'renderPage', {'page': page, 'cacheId': cacheId}))!;
  Future<void> release({String? cacheId}) async {
    if (cacheId == null) return;
    try {
      await channel.invokeMethod<void>('release', {'cacheId': cacheId});
    } on MissingPluginException {
      return;
    }
  }

  Future<String?> dictate(String language) =>
      channel.invokeMethod<String>('dictate', {'language': language});
}
