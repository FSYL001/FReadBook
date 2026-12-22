import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// 1x1 像素的合法 PNG。
final Uint8List tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAFgwJ/lZ8V0wAAAABJRU5ErkJggg==',
);

/// 在内存里构造一本用于测试的 EPUB。
Uint8List buildEpubFixture({
  bool includeToc = true,
  bool useNcx = false,
  bool useHeadings = true,
  bool withLinks = false,
  String title = '测试之书',
  String author = '测试作者',
  String description = '一段简介',
  String extraCss = '',
  String ch1Extra = '',
  bool useSvgAssets = false,
}) {
  final archive = Archive();
  void addText(String name, String content) {
    archive.add(ArchiveFile.bytes(name, utf8.encode(content)));
  }

  addText('mimetype', 'application/epub+zip');
  addText(
    'META-INF/container.xml',
    '<?xml version="1.0" encoding="UTF-8"?>'
        '<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
        '<rootfiles><rootfile full-path="OEBPS/content.opf" '
        'media-type="application/oebps-package+xml"/></rootfiles></container>',
  );
  addText(
    'OEBPS/styles/style.css',
    'body { font-family: serif; } .secret-css { display: none; }',
  );
  final svgIllustration =
      '<svg xmlns="http://www.w3.org/2000/svg" width="120" height="180" viewBox="0 0 120 180">'
      '<rect width="120" height="180" fill="#dbeafe"/>'
      '<text x="10" y="30">Fread</text></svg>';
  if (useSvgAssets) {
    addText('OEBPS/images/cover.svg', svgIllustration);
    addText('OEBPS/images/ill.svg', svgIllustration);
  } else {
    archive.add(ArchiveFile.bytes('OEBPS/images/cover.png', tinyPng));
    archive.add(ArchiveFile.bytes('OEBPS/images/pic.png', tinyPng));
  }

  String chHtml(String body) =>
      '<?xml version="1.0" encoding="utf-8"?>'
      '<html xmlns="http://www.w3.org/1999/xhtml">'
      '<head><title>t</title><link rel="stylesheet" type="text/css" href="../styles/style.css"/>'
      '<style>p { color: red; }$extraCss</style></head><body>$body</body></html>';

  final ch1Base = useHeadings
      ? '<h1>第一章 初见</h1><p>第一段有<strong>粗体</strong>和<em>斜体</em>文字。</p>'
          '<p>第二段 &amp; 特殊&lt;符号&gt;。</p>'
      : '<p>普通段落一。</p><p>普通段落二。</p>';
  final ch1Body = (withLinks
      ? '$ch1Base<p><a href="ch2.xhtml#sec2">跳到第二章锚点</a></p>'
          '<p><a href="ch3.xhtml">跳到第三章</a></p>'
      : ch1Base) +
      ch1Extra;
  final picSrc = useSvgAssets ? '../images/ill.svg' : '../images/pic.png';
  final ch2Body = useHeadings
      ? '<h2>第二章 图片</h2><p>开头的文字。</p><p id="sec2">锚点之后的文字。</p>'
          '<p><img src="$picSrc" alt="插图"/></p>'
      : '<p>普通段落三。</p><p>普通段落四。</p><p><img src="$picSrc" alt="插图"/></p>';
  final ch3Body = useHeadings
      ? '<h1>第三章 尾声</h1><p>全书完。</p>'
      : '<p>普通段落五。</p><p>普通段落六。</p>';

  addText('OEBPS/text/ch1.xhtml', chHtml(ch1Body));
  addText('OEBPS/text/ch2.xhtml', chHtml(ch2Body));
  addText('OEBPS/text/ch3.xhtml', chHtml(ch3Body));

  final manifestExtra = <String>[];
  if (includeToc) {
    if (useNcx) {
      manifestExtra.add(
        '<item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>',
      );
      addText(
        'OEBPS/toc.ncx',
        '<?xml version="1.0" encoding="utf-8"?>'
            '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">'
            '<head/><docTitle><text>测试</text></docTitle><navMap>'
            '<navPoint id="np1" playOrder="1"><navLabel><text>第一卷 起程</text></navLabel>'
            '<content src="text/ch1.xhtml"/>'
            '<navPoint id="np2" playOrder="2"><navLabel><text>第一章 初见</text></navLabel>'
            '<content src="text/ch1.xhtml"/></navPoint>'
            '<navPoint id="np3" playOrder="3"><navLabel><text>第二章 图片</text></navLabel>'
            '<content src="text/ch2.xhtml#sec2"/></navPoint>'
            '</navPoint>'
            '<navPoint id="np4" playOrder="4"><navLabel><text>第三章 尾声</text></navLabel>'
            '<content src="text/ch3.xhtml"/></navPoint>'
            '</navMap></ncx>',
      );
    } else {
      manifestExtra.add(
        '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>',
      );
      addText(
        'OEBPS/nav.xhtml',
        '<?xml version="1.0" encoding="utf-8"?>'
            '<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">'
            '<head><title>目录</title></head><body>'
            '<nav epub:type="toc"><ol>'
            '<li><span>第一卷 起程</span><ol>'
            '<li><a href="text/ch1.xhtml">第一章 初见</a></li>'
            '<li><a href="text/ch2.xhtml#sec2">第二章 图片</a></li>'
            '</ol></li>'
            '<li><a href="text/ch3.xhtml">第三章 尾声</a></li>'
            '</ol></nav></body></html>',
      );
    }
  }

  final opf = '<?xml version="1.0" encoding="utf-8"?>'
      '<package xmlns="http://www.idpf.org/2007/opf" version="${useNcx ? '2.0' : '3.0'}" unique-identifier="bookid">'
      '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
      '<dc:identifier id="bookid">urn:uuid:test-book</dc:identifier>'
      '<dc:title>$title</dc:title>'
      '<dc:creator>$author</dc:creator>'
      '<dc:language>zh-CN</dc:language>'
      '<dc:description>$description</dc:description>'
      '</metadata>'
      '<manifest>'
      '<item id="cover" href="images/cover.${useSvgAssets ? 'svg' : 'png'}" '
      'media-type="${useSvgAssets ? 'image/svg+xml' : 'image/png'}" properties="cover-image"/>'
      '<item id="pic" href="${useSvgAssets ? 'images/ill.svg' : 'images/pic.png'}" '
      'media-type="${useSvgAssets ? 'image/svg+xml' : 'image/png'}"/>'
      '<item id="css" href="styles/style.css" media-type="text/css"/>'
      '<item id="ch1" href="text/ch1.xhtml" media-type="application/xhtml+xml"/>'
      '<item id="ch2" href="text/ch2.xhtml" media-type="application/xhtml+xml"/>'
      '<item id="ch3" href="text/ch3.xhtml" media-type="application/xhtml+xml"/>'
      '${manifestExtra.join()}'
      '</manifest>'
      '<spine${includeToc && useNcx ? ' toc="ncx"' : ''}>'
      '<itemref idref="ch1"/><itemref idref="ch2"/><itemref idref="ch3"/>'
      '</spine>'
      '</package>';
  addText('OEBPS/content.opf', opf);

  final encoded = ZipEncoder().encode(archive);
  return Uint8List.fromList(encoded);
}
