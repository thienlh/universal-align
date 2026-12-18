#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation
import SwiftUI

// Renders a 1024x1024 macOS HIG squircle app icon for Universal Align.
// Usage: swift scripts/generate-icon.swift <output-png-path>

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/AppIcon-1024.png"

let canvasSize = 1024
guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: canvasSize,
    pixelsHigh: canvasSize,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("Failed to allocate bitmap\n", stderr)
    exit(1)
}

guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
    fputs("Failed to create graphics context\n", stderr)
    exit(1)
}
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = nsCtx
let ctx = nsCtx.cgContext
ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)
ctx.interpolationQuality = .high

func color(_ hex: UInt32, alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: [r, g, b, alpha])!
}

func roundedRectPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
    RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect).cgPath
}

let rgb = CGColorSpaceCreateDeviceRGB()

// 1. Authentic macOS HIG squircle rect (824x824 centered in 1024x1024, continuous corner radius 185)
let iconRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let iconPath = roundedRectPath(iconRect, radius: 185)

// Outer macOS Dock drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 32, color: color(0x000000, alpha: 0.40))
ctx.addPath(iconPath)
ctx.setFillColor(color(0x0D1321))
ctx.fillPath()
ctx.restoreGState()

// Clip everything inside the squircle
ctx.saveGState()
ctx.addPath(iconPath)
ctx.clip()

// 2. Rich midnight-indigo to obsidian vertical gradient
if let bgGrad = CGGradient(
    colorsSpace: rgb,
    colors: [color(0x1E2E4A), color(0x121B2E), color(0x090E18)] as CFArray,
    locations: [0.0, 0.52, 1.0]
) {
    ctx.drawLinearGradient(
        bgGrad,
        start: CGPoint(x: 512, y: iconRect.maxY),
        end: CGPoint(x: 512, y: iconRect.minY),
        options: []
    )
}

// Soft studio overhead cyan-blue ambient light (startRadius 0 so no center hole)
if let topGlow = CGGradient(
    colorsSpace: rgb,
    colors: [color(0x38BDF8, alpha: 0.22), color(0x0EA5E9, alpha: 0.06), color(0x0EA5E9, alpha: 0.0)] as CFArray,
    locations: [0.0, 0.48, 1.0]
) {
    ctx.drawRadialGradient(
        topGlow,
        startCenter: CGPoint(x: 512, y: 890),
        startRadius: 0,
        endCenter: CGPoint(x: 512, y: 780),
        endRadius: 560,
        options: [.drawsBeforeStartLocation]
    )
}

// Subtle precision dot grid
ctx.saveGState()
ctx.setFillColor(color(0xFFFFFF, alpha: 0.045))
let gridStep: CGFloat = 46
var gx: CGFloat = iconRect.minX + 44
while gx < iconRect.maxX - 24 {
    var gy: CGFloat = iconRect.minY + 44
    while gy < iconRect.maxY - 24 {
        ctx.fillEllipse(in: CGRect(x: gx - 2, y: gy - 2, width: 4, height: 4))
        gy += gridStep
    }
    gx += gridStep
}
ctx.restoreGState()

// 3. Display Geometry (AppKit bottom-left origin: larger y = higher on screen)
// Left Display (iMac): wider, sleek 4:3/16:11 silhouette with chin + stand
let leftRect = CGRect(x: 168, y: 374, width: 344, height: 300)
// Right Display (MacBook): smaller, lower — TOP edge aligns cleanly ~46% down the iMac
let alignY: CGFloat = 536
let rightHeight: CGFloat = 186
let rightRect = CGRect(x: 554, y: alignY - rightHeight, width: 282, height: rightHeight)
let seamX: CGFloat = (leftRect.maxX + rightRect.minX) / 2.0 // 533

// Soft cyan ambient glow centered at the alignment seam
if let seamGlow = CGGradient(
    colorsSpace: rgb,
    colors: [color(0x22D3EE, alpha: 0.36), color(0x06B6D4, alpha: 0.11), color(0x06B6D4, alpha: 0.0)] as CFArray,
    locations: [0.0, 0.45, 1.0]
) {
    ctx.drawRadialGradient(
        seamGlow,
        startCenter: CGPoint(x: seamX, y: alignY),
        startRadius: 0,
        endCenter: CGPoint(x: seamX, y: alignY),
        endRadius: 260,
        options: [.drawsBeforeStartLocation]
    )
}

func drawDisplay(
    rect: CGRect,
    cornerRadius: CGFloat,
    topColor: CGColor,
    bottomColor: CGColor,
    hasChin: Bool,
    hasLaptopBase: Bool
) {
    let path = roundedRectPath(rect, radius: cornerRadius)

    // Grounded drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 34, color: color(0x000000, alpha: 0.56))
    ctx.addPath(path)
    ctx.setFillColor(color(0x0F172A))
    ctx.fillPath()
    ctx.restoreGState()

    // Interior clipped to display
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    if let screenGrad = CGGradient(
        colorsSpace: rgb,
        colors: [topColor, bottomColor] as CFArray,
        locations: [0.0, 1.0]
    ) {
        ctx.drawLinearGradient(
            screenGrad,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX, y: rect.minY),
            options: []
        )
    }

    // Subtle diagonal glass reflection
    let sheen = CGMutablePath()
    sheen.move(to: CGPoint(x: rect.minX, y: rect.maxY))
    sheen.addLine(to: CGPoint(x: rect.minX + rect.width * 0.70, y: rect.maxY))
    sheen.addLine(to: CGPoint(x: rect.minX + rect.width * 0.24, y: rect.minY))
    sheen.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
    sheen.closeSubpath()
    ctx.addPath(sheen)
    if let sheenGrad = CGGradient(
        colorsSpace: rgb,
        colors: [color(0xFFFFFF, alpha: 0.14), color(0xFFFFFF, alpha: 0.015)] as CFArray,
        locations: [0.0, 1.0]
    ) {
        ctx.saveGState()
        ctx.clip()
        ctx.drawLinearGradient(
            sheenGrad,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX, y: rect.minY),
            options: []
        )
        ctx.restoreGState()
    }

    // Top menu bar strip
    let menuBarH: CGFloat = hasChin ? 20 : 16
    ctx.setFillColor(color(0xFFFFFF, alpha: 0.12))
    ctx.fill(CGRect(x: rect.minX, y: rect.maxY - menuBarH, width: rect.width, height: menuBarH))

    // Anodized silver-slate chin on the iMac
    if hasChin {
        let chinH: CGFloat = 46
        let chinRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: chinH)
        if let chinGrad = CGGradient(
            colorsSpace: rgb,
            colors: [color(0x64748B, alpha: 0.85), color(0x475569, alpha: 0.92)] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.saveGState()
            ctx.clip(to: chinRect)
            ctx.drawLinearGradient(
                chinGrad,
                start: CGPoint(x: chinRect.midX, y: chinRect.maxY),
                end: CGPoint(x: chinRect.midX, y: chinRect.minY),
                options: []
            )
            ctx.restoreGState()
        }
        ctx.setFillColor(color(0xFFFFFF, alpha: 0.22))
        ctx.fill(CGRect(x: rect.minX, y: rect.minY + chinH - 1.5, width: rect.width, height: 1.5))
    }

    ctx.restoreGState()

    // Crisp luminous bezel stroke
    ctx.saveGState()
    ctx.addPath(path)
    ctx.setLineWidth(4.0)
    ctx.setStrokeColor(color(0xE2E8F0, alpha: 0.46))
    ctx.strokePath()
    ctx.restoreGState()

    // Sleek MacBook aluminum base lip
    if hasLaptopBase {
        let baseW = rect.width + 38
        let baseH: CGFloat = 14
        let baseRect = CGRect(x: rect.midX - baseW / 2, y: rect.minY - baseH - 7, width: baseW, height: baseH)
        let basePath = roundedRectPath(baseRect, radius: baseH / 2)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 16, color: color(0x000000, alpha: 0.45))
        ctx.addPath(basePath)
        ctx.clip()
        if let baseGrad = CGGradient(
            colorsSpace: rgb,
            colors: [color(0xE2E8F0, alpha: 0.92), color(0x64748B, alpha: 0.94)] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawLinearGradient(
                baseGrad,
                start: CGPoint(x: baseRect.midX, y: baseRect.maxY),
                end: CGPoint(x: baseRect.midX, y: baseRect.minY),
                options: []
            )
        }
        ctx.restoreGState()
    }
}

// Draw iMac stand (neck + slim foot) behind left display
let neckW: CGFloat = 92
let neckH: CGFloat = 44
let neckRect = CGRect(x: leftRect.midX - neckW / 2, y: leftRect.minY - neckH + 6, width: neckW, height: neckH)
let footW: CGFloat = 144
let footH: CGFloat = 12
let footRect = CGRect(x: leftRect.midX - footW / 2, y: neckRect.minY - 3, width: footW, height: footH)

ctx.saveGState()
ctx.addPath(roundedRectPath(neckRect, radius: 8))
ctx.clip()
if let standGrad = CGGradient(
    colorsSpace: rgb,
    colors: [color(0x475569, alpha: 0.88), color(0x94A3B8, alpha: 0.92)] as CFArray,
    locations: [0.0, 1.0]
) {
    ctx.drawLinearGradient(
        standGrad,
        start: CGPoint(x: neckRect.midX, y: neckRect.maxY),
        end: CGPoint(x: neckRect.midX, y: neckRect.minY),
        options: []
    )
}
ctx.restoreGState()

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 12, color: color(0x000000, alpha: 0.45))
ctx.addPath(roundedRectPath(footRect, radius: footH / 2))
ctx.clip()
if let footGrad = CGGradient(
    colorsSpace: rgb,
    colors: [color(0xCBD5E1, alpha: 0.92), color(0x64748B, alpha: 0.95)] as CFArray,
    locations: [0.0, 1.0]
) {
    ctx.drawLinearGradient(
        footGrad,
        start: CGPoint(x: footRect.midX, y: footRect.maxY),
        end: CGPoint(x: footRect.midX, y: footRect.minY),
        options: []
    )
}
ctx.restoreGState()

// Draw Left (iMac) & Right (MacBook) displays
drawDisplay(
    rect: leftRect,
    cornerRadius: 26,
    topColor: color(0x2B4268),
    bottomColor: color(0x16233A),
    hasChin: true,
    hasLaptopBase: false
)

drawDisplay(
    rect: rightRect,
    cornerRadius: 20,
    topColor: color(0x1F4B75),
    bottomColor: color(0x122843),
    hasChin: false,
    hasLaptopBase: true
)

// 4. Precision ruler ticks along the touching right edge of the left display
ctx.saveGState()
let tickX = leftRect.maxX - 18
for offset in stride(from: -100, through: 100, by: 20) {
    if offset == 0 { continue }
    let ty = alignY + CGFloat(offset)
    if ty > leftRect.minY + 58 && ty < leftRect.maxY - 26 {
        let isMajor = (offset % 40 == 0)
        let len: CGFloat = isMajor ? 18 : 10
        ctx.setStrokeColor(color(0x38BDF8, alpha: isMajor ? 0.58 : 0.32))
        ctx.setLineWidth(isMajor ? 3.5 : 2.5)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: tickX - len, y: ty))
        ctx.addLine(to: CGPoint(x: tickX, y: ty))
        ctx.strokePath()
    }
}
ctx.restoreGState()

// 5. Hero luminous horizontal alignment laser bridging left display -> seam -> top edge of right display
let lineStartX: CGFloat = leftRect.minX + 46
let lineEndX: CGFloat = rightRect.maxX - 18

// Outer soft cyan bloom
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 28, color: color(0x22D3EE, alpha: 0.95))
ctx.setStrokeColor(color(0x22D3EE, alpha: 0.92))
ctx.setLineWidth(11.0)
ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: lineStartX, y: alignY))
ctx.addLine(to: CGPoint(x: lineEndX, y: alignY))
ctx.strokePath()
ctx.restoreGState()

// Pure-white inner laser core
ctx.saveGState()
ctx.setStrokeColor(color(0xFFFFFF, alpha: 0.99))
ctx.setLineWidth(5.5)
ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: lineStartX, y: alignY))
ctx.addLine(to: CGPoint(x: lineEndX, y: alignY))
ctx.strokePath()
ctx.restoreGState()

// 6. Precision Crosshair Reticle right at the alignment seam
let reticleCenter = CGPoint(x: seamX, y: alignY)
let reticleR: CGFloat = 46

// Reticle backdrop glass disc
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 20, color: color(0x000000, alpha: 0.62))
ctx.setFillColor(color(0x0B1526, alpha: 0.90))
ctx.fillEllipse(in: CGRect(x: reticleCenter.x - reticleR, y: reticleCenter.y - reticleR, width: reticleR * 2, height: reticleR * 2))
ctx.restoreGState()

// Glowing cyan reticle ring
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 16, color: color(0x22D3EE, alpha: 0.92))
ctx.setStrokeColor(color(0x38BDF8, alpha: 1.0))
ctx.setLineWidth(6.0)
ctx.strokeEllipse(in: CGRect(x: reticleCenter.x - reticleR, y: reticleCenter.y - reticleR, width: reticleR * 2, height: reticleR * 2))
ctx.restoreGState()

// Vertical crosshair arms (top & bottom)
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 10, color: color(0x22D3EE, alpha: 0.85))
ctx.setStrokeColor(color(0xFFFFFF, alpha: 0.98))
ctx.setLineWidth(5.5)
ctx.setLineCap(.round)
let armInner: CGFloat = 18
let armOuter: CGFloat = 70
ctx.move(to: CGPoint(x: reticleCenter.x, y: reticleCenter.y + armInner))
ctx.addLine(to: CGPoint(x: reticleCenter.x, y: reticleCenter.y + armOuter))
ctx.move(to: CGPoint(x: reticleCenter.x, y: reticleCenter.y - armInner))
ctx.addLine(to: CGPoint(x: reticleCenter.x, y: reticleCenter.y - armOuter))
ctx.strokePath()
ctx.restoreGState()

// Bright center target dot
let dotR: CGFloat = 10
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 12, color: color(0x22D3EE, alpha: 1.0))
ctx.setFillColor(color(0xFFFFFF, alpha: 1.0))
ctx.fillEllipse(in: CGRect(x: reticleCenter.x - dotR, y: reticleCenter.y - dotR, width: dotR * 2, height: dotR * 2))
ctx.restoreGState()

// 7. Subtle top-lit specular glass rim around the squircle edge
ctx.saveGState()
ctx.addPath(iconPath)
ctx.setLineWidth(4.0)
ctx.setStrokeColor(color(0xFFFFFF, alpha: 0.16))
ctx.strokePath()
ctx.restoreGState()

ctx.restoreGState()
NSGraphicsContext.restoreGraphicsState()

guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fputs("Failed to encode PNG\n", stderr)
    exit(1)
}
let outURL = URL(fileURLWithPath: outPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try pngData.write(to: outURL)
print("Generated \(outPath)")
