import AppKit

// Isolate the main sprite from any neighbouring cell bleed, then align its feet.
// This is deterministic atlas preparation, not a generated pose or shape change.
enum SpriteFrame {
    static func mainBounds(_ image: CGImage) -> CGRect {
        let w=image.width,h=image.height
        let rep=NSBitmapImageRep(cgImage:image)
        var opaque=[Bool](repeating:false,count:w*h)
        for y in 1..<(h-1) {for x in 1..<(w-1) {opaque[y*w+x]=(rep.colorAt(x:x,y:y)?.alphaComponent ?? 0)>0.08}}
        var visited=[Bool](repeating:false,count:w*h)
        var best=[Int]()
        for seed in opaque.indices where opaque[seed] && !visited[seed] {
            var queue=[seed],head=0;visited[seed]=true
            while head<queue.count {
                let pixel=queue[head];head += 1
                let x=pixel%w,y=pixel/w
                for (nx,ny) in [(x-1,y),(x+1,y),(x,y-1),(x,y+1)] where nx>=0 && nx<w && ny>=0 && ny<h {
                    let next=ny*w+nx
                    if opaque[next] && !visited[next] {visited[next]=true;queue.append(next)}
                }
            }
            if queue.count>best.count {best=queue}
        }
        guard !best.isEmpty else {return CGRect(x:0,y:0,width:w,height:h)}
        let minX=max(1,best.map{$0%w}.min()!-2),maxX=min(w-2,best.map{$0%w}.max()!+2)
        let minY=max(1,best.map{$0/w}.min()!-2),maxY=min(h-2,best.map{$0/w}.max()!+2)
        return CGRect(x:minX,y:minY,width:maxX-minX+1,height:maxY-minY+1)
    }
    static func prepared(_ image:CGImage, grounded:Bool) -> NSImage {
        let bounds=mainBounds(image)
        guard let crop=image.cropping(to:bounds) else {return NSImage(cgImage:image,size:.zero)}
        if !grounded {return NSImage(cgImage:crop,size:bounds.size)}
        let size=NSSize(width:image.width,height:image.height)
        let output=NSImage(size:size)
        output.lockFocus()
        NSImage(cgImage:crop,size:bounds.size).draw(in:NSRect(x:(size.width-bounds.width)/2,y:4,width:bounds.width,height:bounds.height))
        output.unlockFocus()
        return output
    }
}
