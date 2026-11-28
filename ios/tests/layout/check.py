from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
source = (root / 'MotoNav/RideTools.swift').read_text()
favorites = source[source.index('final class Favorites:'):source.index('/// WGS84 fixes only.')]
models = source[source.index('    struct Fix:'):source.index('    @Published private(set) var rides:')]
summary = source[source.index('struct RideSummary {'):source.index('struct RideHistoryView:')]
presentation = (root / 'MotoNav/RidePresentation.swift').read_text()
power = (root / 'MotoNav/BleHandshakeClock.swift').read_text()
search = (root / 'MotoNav/SearchService.swift').read_text()
categories = search[search.index('enum NearbyCategory:'):search.index('/// 版本：')]
tests = Path(__file__).with_name('main.swift').read_text()
stubs = '''
import Foundation
import Combine
import CoreLocation
enum SearchService {
    struct Place: Codable, Identifiable {
        var id = UUID()
        let name: String
        let address: String
        let lat: Double
        let lng: Double
    }
}
enum NaviBridge {
    static func distM(_ a:Double,_ b:Double,_ c:Double,_ d:Double)->Double {
        CLLocation(latitude:a,longitude:b).distance(from:CLLocation(latitude:c,longitude:d))
    }
}
'''
with tempfile.TemporaryDirectory(prefix='motonav-layout-tests-') as folder:
    folder = Path(folder)
    main = folder / 'main.swift'
    main.write_text(stubs + favorites + '\nstruct RideRecorder {\n' + models + '\n}\n' + summary + presentation + power + categories + tests)
    subprocess.run(['swiftc', str(main), '-o', str(folder / 'test')], check=True)
    subprocess.run([str(folder / 'test')], check=True)
