import Flutter
import UIKit
import Vision

public class IosVisionOcrPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "ios_vision_ocr", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(IosVisionOcrPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "recognizeText" ||
      call.method == "recognizeTextWithGeometry" ||
      call.method == "recognizeTextWithGeometryBytes" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let arguments = call.arguments as? [String: Any],
          let languages = arguments["languages"] as? [String] else {
      result(FlutterError(code: "invalid-image", message: "A cropped image payload and language list are required.", details: nil))
      return
    }
    let sourceImage: UIImage?
    if let imagePath = arguments["imagePath"] as? String {
      sourceImage = UIImage(contentsOfFile: imagePath)
    } else if let imageBytes = arguments["imageBytes"] as? FlutterStandardTypedData {
      sourceImage = UIImage(data: imageBytes.data)
    } else {
      sourceImage = nil
    }
    guard let image = sourceImage, let cgImage = image.cgImage else {
      result(FlutterError(code: "invalid-image", message: "A readable cropped image path or byte payload is required.", details: nil))
      return
    }
    if #unavailable(iOS 17.0) {
      result(FlutterError(code: "thai-vision-unavailable", message: "Thai Vision text recognition requires iOS 17 or later.", details: nil))
      return
    }

    let request = VNRecognizeTextRequest { request, error in
      if let error = error {
        DispatchQueue.main.async {
          result(FlutterError(code: "vision-recognition-failed", message: error.localizedDescription, details: nil))
        }
        return
      }
      let observations = (request.results as? [VNRecognizedTextObservation] ?? [])
        .compactMap { observation -> (text: String, box: CGRect, confidence: Float)? in
          guard let candidate = observation.topCandidates(1).first else { return nil }
          return (candidate.string, observation.boundingBox, candidate.confidence)
        }
        .sorted { $0.box.midY > $1.box.midY }

      var rows: [[(text: String, box: CGRect, confidence: Float)]] = []
      for observation in observations {
        if let lastIndex = rows.indices.last {
          let rowCenter = rows[lastIndex].map { $0.box.midY }.reduce(0, +) / CGFloat(rows[lastIndex].count)
          let tolerance = max(0.012, observation.box.height * 0.6)
          if abs(rowCenter - observation.box.midY) <= tolerance {
            rows[lastIndex].append(observation)
            continue
          }
        }
        rows.append([observation])
      }
      let text = rows.map { row in
        row.sorted { $0.box.minX < $1.box.minX }.map { $0.text }.joined(separator: " | ")
      }.joined(separator: "\n")

      if call.method == "recognizeTextWithGeometry" ||
          call.method == "recognizeTextWithGeometryBytes" {
        let payload: [String: Any] = [
          "text": text,
          "observations": observations.map { item in
            let box = item.box
            return [
              "text": item.text,
              "bounds": [
                "left": Double(box.minX),
                "top": Double(1 - box.maxY),
                "right": Double(box.maxX),
                "bottom": Double(1 - box.minY)
              ],
              "confidence": Double(item.confidence) * 100
            ] as [String: Any]
          }
        ]
        DispatchQueue.main.async { result(payload) }
      } else {
        DispatchQueue.main.async { result(text) }
      }
    }
    request.recognitionLevel = .accurate
    request.recognitionLanguages = languages
    request.usesLanguageCorrection = true
    request.minimumTextHeight = 0.004

    DispatchQueue.global(qos: .userInitiated).async {
      do {
        try VNImageRequestHandler(cgImage: cgImage, options: [:]).perform([request])
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "vision-request-failed", message: error.localizedDescription, details: nil))
        }
      }
    }
  }
}
