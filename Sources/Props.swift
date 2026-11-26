import AppKit
import SwiftUI
import ImageIO

enum PropID: String {
    case toast, kibble, water, feather, rod, ball, fish, box, plant, bed, castle, rug
    var index: Int {
        switch self {
        case .toast: return 0; case .kibble: return 1; case .water: return 2; case .feather: return 3
        case .rod: return 4; case .ball: return 5; case .fish: return 6; case .box: return 7
        case .plant: return 8; case .bed: return 9; case .castle: return 10; case .rug: return 11
        }
    }
    var roomSize: CGFloat {
        switch self { case .toast:return 32;case .kibble,.water:return 55;case .feather:return 30;case .rod:return 90;case .ball:return 32;case .fish:return 50;case .box:return 100;case .plant:return 95;case .bed:return 155;case .castle:return 170;case .rug:return 210 }
    }
    static func care(_ action: CareAction) -> PropID? {
        switch action { case .toast: return .toast; case .kibble: return .kibble; case .water: return .water; case .wand: return .feather; default: return nil }
    }
}

final class PropAtlas {
    static let shared = PropAtlas()
    var images: [NSImage] = []
    init() {
        guard let url = Bundle.main.url(forResource: "props", withExtension: "png"), let source = CGImageSourceCreateWithURL(url as CFURL, nil), let atlas = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }
        let width = Double(atlas.width)/4, height = Double(atlas.height)/3
        for index in 0..<12 {
            let x = floor(Double(index % 4)*width), y = floor(Double(index / 4)*height)
            let rect = CGRect(x:x,y:y,width:floor(Double(index % 4+1)*width)-x,height:floor(Double(index / 4+1)*height)-y)
            if let crop = atlas.cropping(to:rect) { images.append(SpriteFrame.prepared(crop,grounded:false)) }
        }
    }
    func image(_ id: PropID) -> NSImage? { images.indices.contains(id.index) ? images[id.index] : nil }
}

struct PropView: View {
    let id: PropID
    var size: CGFloat = 60
    var body: some View {
        Group { if let image = PropAtlas.shared.image(id) { Image(nsImage:image).resizable().interpolation(.high).scaledToFit() } }
            .frame(width:size,height:size).accessibilityHidden(true)
    }
}

struct RoomWand: View {
    @ObservedObject var store: CompanionStore
    var body: some View {
        ZStack {
            Path { path in
                path.move(to: store.feather.anchor)
                let middle = CGPoint(x:(store.feather.anchor.x+store.feather.point.x)/2, y:(store.feather.anchor.y+store.feather.point.y)/2+8)
                path.addQuadCurve(to:store.feather.point,control:middle)
            }.stroke(Color.brown.opacity(0.65),lineWidth:1.3)
            PropView(id:.rod,size:90).position(x:store.feather.anchor.x+27,y:store.feather.anchor.y-25)
            PropView(id:.feather,size:43).rotationEffect(.radians(atan2(store.feather.point.y-store.feather.anchor.y,store.feather.point.x-store.feather.anchor.x)-Double.pi/2)).position(store.feather.point)
        }.allowsHitTesting(false)
    }
}
