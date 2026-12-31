import PDFKit
import UIKit
import XCTest

@testable import Runner

class ChatFilesTests: XCTestCase {
  private func image(_ width: Int, _ height: Int) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image {
      UIColor.red.setFill()
      $0.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
    }
  }

  private func grey(_ image: CGImage, _ x: Int, _ y: Int) throws -> UInt8 {
    let context = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1,
      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
    let pixel = try XCTUnwrap(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
    context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    return try XCTUnwrap(context.data).load(as: UInt8.self)
  }

  func testPhotoIsResizedAndFlattenedOnWhite() throws {
    let data = try ChatFiles.photo(XCTUnwrap(image(3000, 1000).pngData()), expected: .png)
    let photo = try XCTUnwrap(UIImage(data: data)?.cgImage)
    XCTAssertEqual(photo.width, 1600)
    XCTAssertLessThanOrEqual(abs(photo.height - 533), 1)
    XCTAssertGreaterThan(try grey(photo, 1500, 200), 240)
  }

  func testMismatchedOrBrokenFilesAreRejected() throws {
    let png = try XCTUnwrap(image(20, 20).pngData())
    XCTAssertThrowsError(try ChatFiles.photo(png, expected: .jpeg))
    XCTAssertThrowsError(try ChatFiles.photo(Data("bukan gambar".utf8)))
    XCTAssertThrowsError(try ChatFiles.pdf(png))
    XCTAssertThrowsError(try ChatFiles.pdf(Data("%PDF-1.7 rusak".utf8)))
  }

  func testPdfPagesRenderUprightAndAreLimitedToTen() throws {
    func pdf(_ pages: Int) -> Data {
      UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 400)).pdfData { context in
        for _ in 0..<pages {
          context.beginPage()
          UIColor.black.setFill()
          context.fill(CGRect(x: 0, y: 0, width: 200, height: 40))
        }
      }
    }
    let page = try ChatFiles.render(ChatFiles.pdf(pdf(2)), page: 2)
    let rendered = try XCTUnwrap(UIImage(data: page)?.cgImage)
    XCTAssertEqual(Double(rendered.height) / Double(rendered.width), 2, accuracy: 0.02)
    // The black bar is at the top of the page.
    XCTAssertLessThan(try grey(rendered, 50, 10), 40)
    XCTAssertGreaterThan(try grey(rendered, 50, rendered.height - 10), 215)
    XCTAssertThrowsError(try ChatFiles.render(ChatFiles.pdf(pdf(2)), page: 3))
    XCTAssertThrowsError(try ChatFiles.pdf(pdf(11)))
  }

  func testFileNames() {
    XCTAssertNoThrow(try ChatFiles.checkName("Struk belanja (1).pdf"))
    for name in ["", ".struk.pdf", "a/b.pdf", "struk.exe.pdf", String(repeating: "a", count: 121)] {
      XCTAssertThrowsError(try ChatFiles.checkName(name), name)
    }
  }
}
