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
let mobile = CommandLine.arguments.contains("--iphone")
let output = mobile ? [("iPhone",1024,1024),("60x60@2x",120,120),("60x60@3x",180,180)] : [("Large",1280,768),("Small",400,240)]
for (label,w,h) in output {
    for layer in mobile ? ["Preview"] : ["Back","Front","Preview"] {
        let c = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:rgb,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        if mobile {
            let scale=CGFloat(w)/704
            c.scaleBy(x:scale,y:scale)
            c.translateBy(x:-301,y:-32)
        } else { c.scaleBy(x:CGFloat(w)/1280,y:CGFloat(h)/768) }
        if layer != "Front" {
            c.drawLinearGradient(gradient([color(0x282b30),color(0x0c0d10),color(0x050506)]),
                                 start:CGPoint(x:460,y:768),end:CGPoint(x:790,y:0),
                                 options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        }
        if layer != "Back" {
            // A single continuous ribbon. The open counter doubles as a play symbol.
            let mark = CGMutablePath()
            mark.move(to:CGPoint(x:481,y:380))
            mark.addLine(to:CGPoint(x:481,y:522))
            mark.addCurve(to:CGPoint(x:581,y:580),control1:CGPoint(x:481,y:582),control2:CGPoint(x:529,y:610))
            mark.addLine(to:CGPoint(x:827,y:438))
            mark.addCurve(to:CGPoint(x:827,y:330),control1:CGPoint(x:878,y:409),control2:CGPoint(x:878,y:359))
            mark.addLine(to:CGPoint(x:536,y:162))
            mark.addCurve(to:CGPoint(x:481,y:194),control1:CGPoint(x:510,y:147),control2:CGPoint(x:481,y:163))
            mark.addLine(to:CGPoint(x:481,y:228))
            mark.addCurve(to:CGPoint(x:506,y:271),control1:CGPoint(x:481,y:247),control2:CGPoint(x:489,y:261))
            mark.addLine(to:CGPoint(x:694,y:379))
            mark.addQuadCurve(to:CGPoint(x:694,y:389),control:CGPoint(x:703,y:384))
            mark.addLine(to:CGPoint(x:590,y:449))
            mark.addQuadCurve(to:CGPoint(x:580,y:443),control:CGPoint(x:580,y:455))
            mark.addLine(to:CGPoint(x:580,y:414))
            mark.addCurve(to:CGPoint(x:556,y:372),control1:CGPoint(x:580,y:395),control2:CGPoint(x:572,y:382))
            mark.addLine(to:CGPoint(x:513,y:347))
            mark.addCurve(to:CGPoint(x:481,y:365),control1:CGPoint(x:499,y:339),control2:CGPoint(x:481,y:347))
            mark.closeSubpath()
            c.addPath(mark)
            c.clip()
            c.drawLinearGradient(gradient([color(0xffffff),color(0xe4e7ed)]),
                                 start:CGPoint(x:640,y:540),end:CGPoint(x:640,y:140),
                                 options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        }
        let url = mobile ? URL(fileURLWithPath:"packaging/iphone/AppIcon\(label).png") : layer=="Preview" ? URL(fileURLWithPath:"packaging/tvos/MPGC-\(label).png") : catalog.appendingPathComponent("App Icon - \(label).imagestack/\(layer).imagestacklayer/Content.imageset/\(layer.lowercased()).png")
        try! NSBitmapImageRep(cgImage:c.makeImage()!).representation(using:.png,properties:[:])!.write(to:url)
    }
}
