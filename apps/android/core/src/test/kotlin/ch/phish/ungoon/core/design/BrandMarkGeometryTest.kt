package ch.phish.ungoon.core.design

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Twin of `BrandMarkGeometryTests.swift` (without the size of the iOS block screen bitmap). */
class BrandMarkGeometryTest {
    private val mark = BrandMarkGeometry

    @Test fun ringIsOpenAtTheTop() {
        assertEquals(300.0, BrandMarkGeometry.ARC_SWEEP_DEGREES, 1e-9)
        assertEquals(-60.0, BrandMarkGeometry.ARC_START_DEGREES, 1e-9)
        assertEquals(240.0, BrandMarkGeometry.ARC_END_DEGREES, 1e-9)
        val start = mark.pointOnRing(BrandMarkGeometry.ARC_START_DEGREES)
        val end = mark.pointOnRing(BrandMarkGeometry.ARC_END_DEGREES)
        assertEquals(start.y, end.y, 1e-9)
        assertEquals(start.x - 0.5, 0.5 - end.x, 1e-9)
        assertTrue(start.x > 0.5 && start.y < 0.5)
    }

    @Test fun ringFillsItsSquare() {
        assertEquals(0.5, BrandMarkGeometry.RING_RADIUS_RATIO + BrandMarkGeometry.STROKE_RATIO / 2, 1e-9)
        assertEquals(UnitPoint(0.5, 0.5), mark.centre)
    }

    @Test fun dotSitsInTheGap() {
        assertEquals(0.5, mark.dotCentre.x, 1e-9)
        assertEquals(0.5 - BrandMarkGeometry.RING_RADIUS_RATIO, mark.dotCentre.y, 1e-9)
        assertTrue(mark.dotCentre.y - BrandMarkGeometry.DOT_DIAMETER_RATIO / 2 >= 0)
        assertTrue(mark.dotClearance > 0.03)
        assertTrue(BrandMarkGeometry.DOT_DIAMETER_RATIO >= BrandMarkGeometry.STROKE_RATIO)
    }

    @Test fun iconGeometry() {
        assertEquals(0.09, BrandMarkGeometry.ICON_STROKE_RATIO, 0.005)
        val frame = mark.markFrame(1024.0)
        assertEquals(1024 * BrandMarkGeometry.ICON_MARK_SIDE_RATIO, frame.side, 1e-9)
        assertEquals(1024.0, frame.inset * 2 + frame.side, 1e-9)
        val diskRadius = 1024 * BrandMarkGeometry.DISK_DIAMETER_RATIO / 2
        assertTrue(diskRadius - frame.side / 2 >= frame.side * BrandMarkGeometry.STROKE_RATIO)
    }

    @Test fun markIsReadableAtBlockScreenSize() {
        val side = 60 * BrandMarkGeometry.ICON_MARK_SIDE_RATIO
        assertTrue(side >= 30 && side * BrandMarkGeometry.STROKE_RATIO >= 4)
    }
}
