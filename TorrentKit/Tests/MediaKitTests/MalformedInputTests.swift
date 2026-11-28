import XCTest
@testable import MediaKit

/// Offsets, sizes and counts from the file are untrusted: out-of-range values must fail or be skipped, not trap.
final class MalformedInputTests: XCTestCase {
    private func be32(_ v: UInt32) -> [UInt8] { (0..<4).reversed().map { UInt8((v >> (8 * UInt32($0))) & 0xFF) } }
    private func be64(_ v: UInt64) -> [UInt8] { be32(UInt32(v >> 32)) + be32(UInt32(v & 0xFFFF_FFFF)) }
    private func box(_ type: String, _ payload: [UInt8]) -> [UInt8] { be32(UInt32(8 + payload.count)) + Array(type.utf8) + payload }
    private func box(_ type: String, _ children: [[UInt8]]) -> [UInt8] { box(type, children.flatMap { $0 }) }

    func testMatroskaPositionsNearInt64Max() {
        let seekHead = E.el(MKV.seek, [E.el(MKV.seekID, E.id(MKV.cues)), E.uint(MKV.seekPosition, UInt64.max)])
        var seeks: [UInt32: Int64] = [:]
        MatroskaIndex.parseSeekHead(seekHead, segmentStart: 100, into: &seeks)
        XCTAssertNil(seeks[MKV.cues])

        func cue(_ time: UInt64, cluster: UInt64, relative: UInt64) -> [UInt8] {
            E.el(MKV.cuePoint, [E.uint(MKV.cueTime, time), E.el(MKV.cueTrackPositions, [
                E.uint(MKV.cueTrack, 1), E.uint(MKV.cueClusterPosition, cluster), E.uint(MKV.cueRelativePosition, relative),
            ])])
        }
        let cues = cue(0, cluster: UInt64.max, relative: 0) + cue(1000, cluster: 10, relative: UInt64.max)
        let keyframes = MatroskaIndex.parseCues(cues, track: 1, scale: 1_000_000, segmentStart: 100)
        XCTAssertEqual(keyframes.map(\.clusterOffset), [110])
        XCTAssertNil(keyframes.first?.relativeOffset)
    }

    func testMP4BoxSizesNearIntMax() async throws {
        let huge = be32(1) + Array("free".utf8) + be64(UInt64.max)
        XCTAssertTrue(MP4Index.children(huge, 0..<huge.count).isEmpty)

        let file = box("ftyp", [UInt8](repeating: 0, count: 8)) + huge + [UInt8](repeating: 0, count: 64)
        let src = MemorySource(file)
        do {
            _ = try await MP4Index.load(fileLength: src.length, read: src.read)
            XCTFail("expected no index")
        } catch {
            XCTAssertEqual(error as? MediaIndexError, .noKeyframeIndex)
        }
    }

    private func videoTrak(mdhd: [UInt8], stbl extra: [[UInt8]], edts: [UInt8] = []) -> [UInt8] {
        let hdlr = box("hdlr", [0, 0, 0, 0] + [0, 0, 0, 0] + Array("vide".utf8) + [UInt8](repeating: 0, count: 13))
        let entry = be32(86) + Array("avc1".utf8) + [UInt8](repeating: 0, count: 78)
        let stsd = box("stsd", [0, 0, 0, 0] + be32(1) + entry)
        let stbl = box("stbl", [stsd] + extra)
        return box("trak", [edts, box("mdia", [hdlr, box("minf", [stbl]), mdhd])])
    }

    func testMP4EmptyMdhdAtEndOfMoov() {
        let moov = videoTrak(mdhd: box("mdhd", [UInt8]()), stbl: [])
        XCTAssertThrowsError(try MP4Index.parse(moov: moov, fileLength: 1000, read: { _, _ in nil }))
    }

    func testMP4HugeCountsAndOffsets() throws {
        let mdhd = box("mdhd", [0, 0, 0, 0] + be32(0) + be32(0) + be32(1000) + be32(1000))
        let stts = box("stts", [0, 0, 0, 0] + be32(1) + be32(0xFFFF_FFFF) + be32(0xFFFF_FFFF))
        let stsc = box("stsc", [0, 0, 0, 0] + be32(1) + be32(1) + be32(0xFFFF_FFFF) + be32(1))
        let stsz = box("stsz", [0, 0, 0, 0] + be32(1) + be32(0xFFFF_FFFF))  // uniform 1-byte samples, no stss
        // Edit list starting at Int64.min.
        let elst = box("elst", [1, 0, 0, 0] + be32(1) + be64(10) + be64(0x8000_0000_0000_0000) + be32(0x0001_0000))
        let edts = box("edts", [elst])

        let stco = box("stco", [0, 0, 0, 0] + be32(1) + be32(0))
        let index = try MP4Index.parse(moov: videoTrak(mdhd: mdhd, stbl: [stts, stsc, stsz, stco], edts: edts),
                                       fileLength: 1000, read: { _, _ in nil })
        XCTAssertLessThanOrEqual(index.keyframes.count, 1000)
        XCTAssertTrue(index.keyframes.allSatisfy { $0.time.isFinite })

        // A co64 count far beyond its entries, pointing past the end of the file.
        let co64 = box("co64", [0, 0, 0, 0] + be32(0xFFFF_FFFF) + be64(UInt64.max))
        XCTAssertThrowsError(try MP4Index.parse(moov: videoTrak(mdhd: mdhd, stbl: [stts, stsc, stsz, co64]),
                                                fileLength: 1000, read: { _, _ in nil }))
    }
}
