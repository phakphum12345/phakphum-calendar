import Flutter
import UIKit
import Vision

public class IosVisionOcrPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "ios_vision_ocr",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(IosVisionOcrPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "recognizeText" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard
      let arguments = call.arguments as? [String: Any],
      let imagePath = arguments["imagePath"] as? String,
      let languages = arguments["languages"] as? [String],
      let image = UIImage(contentsOfFile: imagePath),
      let cgImage = image.cgImage
    else {
      result(FlutterError(
        code: "invalid-image",
        message: "A readable cropped image path and language list are required.",
        details: nil
      ))
      return
    }

    if #unavailable(iOS 17.0) {
      result(FlutterError(
        code: "thai-vision-unavailable",
        message: "Thai Vision text recognition requires iOS 17 or later.",
        details: nil
      ))
      return
    }

    let request = VNRecognizeTextRequest { request, error in
      if let error = error {
        DispatchQueue.main.async {
          result(FlutterError(
            code: "vision-recognition-failed",
            message: error.localizedDescription,
            details: nil
          ))
        }
        return
      }

      let observations = (request.results as? [VNRecognizedTextObservation] ?? [])
        .sorted {
          if abs($0.boundingBox.midY - $1.boundingBox.midY) > 0.012 {
            return $0.boundingBox.midY > $1.boundingBox.midY
          }
          return $0.boundingBox.minX < $1.boundingBox.minX
        }
      let text = observations
        .compactMap { $0.topCandidates(1).first?.string }
        .joined(separator: "\n")
      DispatchQueue.main.async {
        result(text)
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
          result(FlutterError(
            code: "vision-request-failed",
            message: error.localizedDescription,
            details: nil
          ))
        }
      }
    }
  }
}
