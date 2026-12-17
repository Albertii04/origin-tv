// Run from the repository root with swift packaging/tvos/Icon.swift
import AppKit
let catalog = URL(fileURLWithPath: "packaging/tvos/Assets.xcassets/App Icon & Top Shelf Image.brandassets")
let rgb = CGColorSpaceCreateDeviceRGB()
func color(_ hex: Int, _ alpha: Double = 1) -> CGColor {
    return CGColor(red: Double(hex >> 16)/255, green: Double(hex >> 8 & 255)/255, blue: Double(hex & 255)/255, alpha: alpha)
}
func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: rgb, colors: colors as CFArray, locations: nil)!
}
for (label,w,h) in [("Large",1280,768),("Small",400,240)] {
    for layer in ["Back","Front","Preview"] {
        let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.scaleBy(x:CGFloat(w)/1280,y:CGFloat(h)/768)
        if layer != "Front" {
            c.drawLinearGradient(gradient([color(0x040822),color(0x102454),color(0x110b35)]),start:.zero,end:CGPoint(x:1200,y:768),options:[.drawsAfterEndLocation])
            func bloom(_ x: CGFloat,_ y: CGFloat,_ radius: CGFloat,_ hue: Int,_ a: Double) {
                let p=CGPoint(x:x,y:y)
                c.drawRadialGradient(gradient([color(hue,a),color(hue,0)]),startCenter:p,startRadius:0,endCenter:p,endRadius:radius,options:[])
            }
            bloom(288,808,705,0x04cfe5,0.54)
            bloom(1100,12,792,0x6a34fe,0.78)
            bloom(628,315,375,0x000321,0.67)
        }
        if layer != "Back" {
            // Folded M on two planes, with a triangular play aperture.
            func facet(_ p:[(Int,Int)],_ colors:[Int],_ reverse:Bool=false) {
                let path=CGMutablePath()
                path.addLines(between:p.map{CGPoint(x:$0.0,y:$0.1)})
                path.closeSubpath()
                c.saveGState()
                c.addPath(path); c.clip()
                c.drawLinearGradient(gradient(colors.map{color($0)}),start:CGPoint(x:reverse ? 878:435,y:635),end:CGPoint(x:reverse ? 556:725,y:298),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
                c.restoreGState()
                c.addPath(path); c.setStrokeColor(color(0xffffff,0.34)); c.setLineWidth(1.7); c.strokePath()
            }
            facet([(407,320),(407,612),(526,612),(526,364)], [0xa8ffff,0x1ccbff,0x1848dc])
            facet([(407,612),(526,612),(747,405),(640,344)], [0xfaffff,0x8bf8ff,0x22a2fd])
            facet([(640,505),(754,612),(873,612),(640,344)], [0xefffff,0x65b2ff,0x6751ff],true)
            facet([(754,476),(873,612),(873,320),(754,364)], [0xe8ecff,0x9588ff,0x5634ea],true)
            facet([(605,414),(605,310),(696,362)], [0xffffff,0xf5ffff])
            let font = NSFont.systemFont(ofSize:100,weight:.heavy)
            let text = NSAttributedString(string:"MPGC.TV",attributes:[.font:font,.foregroundColor:NSColor.white,.kern:6])
            let line=CTLineCreateWithAttributedString(text)
            c.textPosition=CGPoint(x:(1280-CTLineGetTypographicBounds(line,nil,nil,nil))/2,y:156)
            CTLineDraw(line,c)
        }
        let url = layer=="Preview" ? URL(fileURLWithPath:"packaging/tvos/MPGC-\(label).png") : catalog.appendingPathComponent("App Icon - \(label).imagestack/\(layer).imagestacklayer/Content.imageset/\(layer.lowercased()).png")
        try! NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!.write(to:url)
    }
}
