import UIKit
import ExpoModulesCore

@ExpoModule("FlightHinge")
public final class FlightHingeModule: Module {
  @MainActor private var observation: UIInteraction?
  @MainActor private var angle = -1.0

  @JS @MainActor
  func readAngle() async -> Double {
    if #available(iOS 27.1, *) {
      if let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first,
         observation?.view !== window {
        if let previous = observation { previous.view?.removeInteraction(previous) }
        let listener = UIHingeInteraction { [weak self] _, update in
          self?.angle = update.hinge.map { Double($0.angle) } ?? -1
        }
        observation = listener
        window.addInteraction(listener)
      }
    }
    return angle
  }
}
