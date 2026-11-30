// swift icon.swift OUT.png: HakiReboot's icon, 1024 x 1024, no alpha: a power mark drawn here (not an SF Symbol, which
// may not be used in an app icon) on a dark gradient.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else { fatalError("usage: swift icon.swift OUT.png") }
let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
// RGBX: opaque, as an app icon must be
guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fatalError("no context") }

let top = CGColor(srgbRed: 0.20, green: 0.22, blue: 0.30, alpha: 1)
let bottom = CGColor(srgbRed: 0.05, green: 0.05, blue: 0.08, alpha: 1)
let gradient = CGGradient(colorsSpace: space, colors: [top, bottom] as CFArray, locations: [0, 1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: CGFloat(size)), end: .zero, options: [])

let center = CGPoint(x: 512, y: 488)
let radius: CGFloat = 250
context.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
context.setLineWidth(68)
context.setLineCap(.round)
// the ring, open at the top (y up: angles from the right, counterclockwise)
let gap = CGFloat.pi * 42 / 180
context.addArc(center: center, radius: radius, startAngle: .pi / 2 + gap, endAngle: .pi / 2 - gap, clockwise: false)
context.strokePath()
context.move(to: CGPoint(x: center.x, y: center.y + 60))
context.addLine(to: CGPoint(x: center.x, y: center.y + radius + 40))
context.strokePath()

let image = context.makeImage()!
let url = URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL
let out = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(out, image, nil)
guard CGImageDestinationFinalize(out) else { fatalError("PNG not written") }
