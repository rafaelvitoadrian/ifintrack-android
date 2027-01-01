import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

/// Jawaban Tebby sebagai Markdown, tanpa memuat gambar.
///
/// Nama transaksi, struk, dan PDF ikut dibaca model, jadi teks di dalamnya bisa
/// menyuruh model menulis `![](https://situs/?saldo=...)`. Widget bawaan langsung
/// membuka alamat itu dan membocorkan data; di sini hanya keterangannya yang tampil.
class AiMarkdown extends StatelessWidget {
  final String data;
  final Color color;
  const AiMarkdown({super.key, required this.data, required this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MarkdownBody(
      data: data,
      selectable: true,
      softLineBreak: true,
      sizedImageBuilder: (image) => Text(image.alt ?? ''),
      styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
        p: theme.textTheme.bodyMedium?.copyWith(color: color, height: 1.7),
      ),
    );
  }
}
