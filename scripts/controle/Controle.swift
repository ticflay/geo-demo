import CoreLocation
import UIKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate, CLLocationManagerDelegate {
  var window: UIWindow?
  let manager = CLLocationManager()
  let output = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("posicoes.txt")

  func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    window = UIWindow(frame: UIScreen.main.bounds)
    window?.rootViewController = UIViewController()
    window?.makeKeyAndVisible()

    let arguments = ProcessInfo.processInfo.arguments
    try? "".write(to: output, atomically: true, encoding: .utf8)
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyBest
    if arguments.contains("filtro") { manager.distanceFilter = 50 }
    if arguments.contains("significativas") { manager.startMonitoringSignificantLocationChanges() }
    manager.startUpdatingLocation()
    return true
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    write(locations.map { "\($0.timestamp.timeIntervalSince1970) \($0.coordinate.latitude) \($0.coordinate.longitude)" }.joined(separator: "\n"))
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    write("erro \(error)")
  }

  func write(_ line: String) {
    guard let handle = try? FileHandle(forWritingTo: output) else { return }
    handle.seekToEndOfFile()
    handle.write((line + "\n").data(using: .utf8) ?? Data())
    handle.closeFile()
  }
}
