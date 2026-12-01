import DimmerCore
import DisplayIO
import Foundation

@main
struct Probe {
    static func main() async {
        let arguments = CommandLine.arguments.dropFirst()
        guard let uuid = arguments.first, arguments.count <= 2 else {
            print("usage: dimmer-probe <display uuid> [percent]\n\nonline displays:")
            for display in onlineDisplays() {
                print("  \(display.uuid)\(display.isBuiltin ? " (built in)" : "")")
            }
            exit(2)
        }
        do {
            let display = try DDCDisplay(uuid: uuid)
            let (current, maximum) = try await display.getVCP(DDC.vcpLuminance)
            print("current=\(current) maximum=\(maximum)")
            guard let argument = arguments.dropFirst().first else { return }
            guard let pct = Int(argument), (0...100).contains(pct) else {
                print("percent \"\(argument)\" is not between 0 and 100")
                exit(2)
            }
            try await display.setVCP(DDC.vcpLuminance, percentOf(pct, maximum))
            let (after, _) = try await display.getVCP(DDC.vcpLuminance)
            print("set to \(percentOf(pct, maximum)), now current=\(after)")
        } catch {
            print("\(uuid): \(error)")
            exit(1)
        }
    }
}
