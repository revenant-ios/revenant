#include "RevenantSKOutline.h"

#include <algorithm>
#include <cmath>
#include <map>
#include <utility>

namespace {

typedef RevenantSKPoint Point;

const size_t REVENANT_OUTLINE_MAX_VERTICES = 8;

double cross(const Point &o, const Point &a, const Point &b)
{
    return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);
}

double signedArea(const std::vector<Point> &polygon)
{
    double twice = 0;
    size_t count = polygon.size();
    for (size_t index = 0; index < count; index++) {
        const Point &a = polygon[index];
        const Point &b = polygon[(index + 1) % count];
        twice += a.x * b.y - b.x * a.y;
    }
    return twice / 2;
}

bool isConvex(const std::vector<Point> &polygon)
{
    size_t count = polygon.size();
    if (count < 3) {
        return false;
    }
    for (size_t index = 0; index < count; index++) {
        if (cross(polygon[index], polygon[(index + 1) % count], polygon[(index + 2) % count]) < -1e-9) {
            return false;
        }
    }
    return true;
}

struct Grid {
    const std::vector<float> &alpha;
    int width;
    int height;
    float threshold;

    float value(long gx, long gy) const
    {
        if (gx < 1 || gy < 1 || gx > width || gy > height) {
            return 0;
        }
        return alpha[(size_t)((gy - 1) * width + (gx - 1))];
    }

    bool inside(long gx, long gy) const
    {
        return value(gx, gy) >= threshold;
    }

    long edgeId(long gx, long gy, bool vertical) const
    {
        return 2 * (gy * (width + 2) + gx) + (vertical ? 1 : 0);
    }

    void edgeEnds(long id, long &gx1, long &gy1, long &gx2, long &gy2) const
    {
        long base = id / 2;
        gx1 = base % (width + 2);
        gy1 = base / (width + 2);
        if (id % 2 == 0) {
            gx2 = gx1 + 1;
            gy2 = gy1;
        } else {
            gx2 = gx1;
            gy2 = gy1 + 1;
        }
    }

    Point crossing(long id) const
    {
        long gx1, gy1, gx2, gy2;
        edgeEnds(id, gx1, gy1, gx2, gy2);
        double t = inside(gx1, gy1) ? 0.0 : 1.0;
        Point p;
        p.x = (double)(gx1 - 1) + t * (double)(gx2 - gx1);
        p.y = (double)(gy1 - 1) + t * (double)(gy2 - gy1);
        return p;
    }
};

std::vector<std::vector<Point> > contours(const Grid &grid)
{
    std::vector<std::pair<long, long> > segments;
    for (long cy = 0; cy <= grid.height; cy++) {
        for (long cx = 0; cx <= grid.width; cx++) {
            bool in0 = grid.inside(cx, cy);
            bool in1 = grid.inside(cx + 1, cy);
            bool in2 = grid.inside(cx + 1, cy + 1);
            bool in3 = grid.inside(cx, cy + 1);
            long e0 = grid.edgeId(cx, cy, false);
            long e1 = grid.edgeId(cx + 1, cy, true);
            long e2 = grid.edgeId(cx, cy + 1, false);
            long e3 = grid.edgeId(cx, cy, true);
            std::vector<long> crossings;
            if (in0 != in1) crossings.push_back(e0);
            if (in1 != in2) crossings.push_back(e1);
            if (in2 != in3) crossings.push_back(e2);
            if (in3 != in0) crossings.push_back(e3);
            if (crossings.size() == 2) {
                segments.push_back(std::make_pair(crossings[0], crossings[1]));
            } else if (crossings.size() == 4) {
                double centre = (grid.value(cx, cy) + grid.value(cx + 1, cy) + grid.value(cx + 1, cy + 1) + grid.value(cx, cy + 1)) / 4;
                bool centreInside = centre >= grid.threshold;
                if (in0) {
                    if (centreInside) {
                        segments.push_back(std::make_pair(e1, e0));
                        segments.push_back(std::make_pair(e2, e3));
                    } else {
                        segments.push_back(std::make_pair(e3, e0));
                        segments.push_back(std::make_pair(e1, e2));
                    }
                } else {
                    if (centreInside) {
                        segments.push_back(std::make_pair(e3, e0));
                        segments.push_back(std::make_pair(e1, e2));
                    } else {
                        segments.push_back(std::make_pair(e0, e1));
                        segments.push_back(std::make_pair(e2, e3));
                    }
                }
            }
        }
    }

    std::map<long, std::vector<size_t> > incident;
    for (size_t index = 0; index < segments.size(); index++) {
        incident[segments[index].first].push_back(index);
        incident[segments[index].second].push_back(index);
    }

    std::vector<std::vector<Point> > loops;
    std::vector<bool> visited(segments.size(), false);
    for (size_t index = 0; index < segments.size(); index++) {
        if (visited[index]) {
            continue;
        }
        visited[index] = true;
        long start = segments[index].first;
        long current = segments[index].second;
        std::vector<long> ids;
        ids.push_back(start);
        ids.push_back(current);
        while (true) {
            const std::vector<size_t> &next = incident[current];
            size_t found = segments.size();
            for (size_t candidate : next) {
                if (!visited[candidate]) {
                    found = candidate;
                    break;
                }
            }
            if (found == segments.size()) {
                break;
            }
            visited[found] = true;
            long other = segments[found].first == current ? segments[found].second : segments[found].first;
            if (other == start) {
                break;
            }
            ids.push_back(other);
            current = other;
        }
        std::vector<Point> loop;
        for (long id : ids) {
            loop.push_back(grid.crossing(id));
        }
        loops.push_back(loop);
    }
    return loops;
}

void simplifyOpen(const std::vector<Point> &points, size_t first, size_t last, double tolerance, std::vector<bool> &keep)
{
    if (last <= first + 1) {
        return;
    }
    double longest = -1;
    size_t farthest = first;
    for (size_t index = first + 1; index < last; index++) {
        double ax = points[last].x - points[first].x;
        double ay = points[last].y - points[first].y;
        double length = std::sqrt(ax * ax + ay * ay);
        double distance;
        if (length == 0) {
            double dx = points[index].x - points[first].x;
            double dy = points[index].y - points[first].y;
            distance = std::sqrt(dx * dx + dy * dy);
        } else {
            distance = std::fabs(cross(points[first], points[last], points[index])) / length;
        }
        if (distance > longest) {
            longest = distance;
            farthest = index;
        }
    }
    if (longest > tolerance) {
        keep[farthest] = true;
        simplifyOpen(points, first, farthest, tolerance, keep);
        simplifyOpen(points, farthest, last, tolerance, keep);
    }
}

std::vector<Point> simplifyClosed(const std::vector<Point> &loop, double tolerance)
{
    if (loop.size() <= 4) {
        return loop;
    }
    size_t farthest = 1;
    double longest = -1;
    for (size_t index = 1; index < loop.size(); index++) {
        double dx = loop[index].x - loop[0].x;
        double dy = loop[index].y - loop[0].y;
        double distance = dx * dx + dy * dy;
        if (distance > longest) {
            longest = distance;
            farthest = index;
        }
    }
    std::vector<Point> ring = loop;
    ring.push_back(loop[0]);
    std::vector<bool> keep(ring.size(), false);
    keep[0] = true;
    keep[farthest] = true;
    keep[ring.size() - 1] = true;
    simplifyOpen(ring, 0, farthest, tolerance, keep);
    simplifyOpen(ring, farthest, ring.size() - 1, tolerance, keep);
    std::vector<Point> result;
    for (size_t index = 0; index + 1 < ring.size(); index++) {
        if (keep[index]) {
            result.push_back(ring[index]);
        }
    }
    return result;
}

bool segmentsCross(const Point &a, const Point &b, const Point &c, const Point &d)
{
    double d1 = cross(a, b, c);
    double d2 = cross(a, b, d);
    double d3 = cross(c, d, a);
    double d4 = cross(c, d, b);
    return ((d1 > 1e-9 && d2 < -1e-9) || (d1 < -1e-9 && d2 > 1e-9)) && ((d3 > 1e-9 && d4 < -1e-9) || (d3 < -1e-9 && d4 > 1e-9));
}

bool visible(const Point &from, const Point &to, const std::vector<std::vector<Point> > &rings)
{
    for (const std::vector<Point> &ring : rings) {
        size_t count = ring.size();
        for (size_t index = 0; index < count; index++) {
            const Point &a = ring[index];
            const Point &b = ring[(index + 1) % count];
            if (segmentsCross(from, to, a, b)) {
                return false;
            }
        }
    }
    return true;
}

bool insideTriangle(const Point &p, const Point &a, const Point &b, const Point &c)
{
    double d1 = cross(a, b, p);
    double d2 = cross(b, c, p);
    double d3 = cross(c, a, p);
    return d1 >= 0 && d2 >= 0 && d3 >= 0;
}

std::vector<std::vector<Point> > triangulate(std::vector<Point> polygon)
{
    std::vector<std::vector<Point> > triangles;
    if (signedArea(polygon) < 0) {
        std::reverse(polygon.begin(), polygon.end());
    }
    std::vector<size_t> remaining(polygon.size());
    for (size_t index = 0; index < polygon.size(); index++) {
        remaining[index] = index;
    }
    size_t guard = 0;
    while (remaining.size() > 3 && guard < polygon.size() * polygon.size() * 4) {
        guard++;
        bool clipped = false;
        size_t count = remaining.size();
        for (size_t index = 0; index < count && !clipped; index++) {
            size_t ia = remaining[(index + count - 1) % count];
            size_t ib = remaining[index];
            size_t ic = remaining[(index + 1) % count];
            const Point &a = polygon[ia];
            const Point &b = polygon[ib];
            const Point &c = polygon[ic];
            if (cross(a, b, c) <= 1e-12) {
                continue;
            }
            bool blocked = false;
            for (size_t other : remaining) {
                if (other == ia || other == ib || other == ic) {
                    continue;
                }
                const Point &p = polygon[other];
                if ((p.x == a.x && p.y == a.y) || (p.x == b.x && p.y == b.y) || (p.x == c.x && p.y == c.y)) {
                    continue;
                }
                if (insideTriangle(p, a, b, c)) {
                    blocked = true;
                    break;
                }
            }
            if (blocked) {
                continue;
            }
            triangles.push_back(std::vector<Point>{a, b, c});
            remaining.erase(remaining.begin() + (long)index);
            clipped = true;
        }
        if (!clipped) {
            break;
        }
    }
    if (remaining.size() == 3) {
        triangles.push_back(std::vector<Point>{polygon[remaining[0]], polygon[remaining[1]], polygon[remaining[2]]});
    }
    return triangles;
}

std::vector<Point> bridgeHoles(const std::vector<Point> &outer, const std::vector<std::vector<Point> > &holes)
{
    std::vector<Point> merged = outer;
    std::vector<std::vector<Point> > pending = holes;
    std::sort(pending.begin(), pending.end(), [](const std::vector<Point> &a, const std::vector<Point> &b) {
        double ma = a[0].x, mb = b[0].x;
        for (const Point &p : a) ma = std::max(ma, p.x);
        for (const Point &p : b) mb = std::max(mb, p.x);
        return ma > mb;
    });
    for (std::vector<Point> hole : pending) {
        if (signedArea(hole) > 0) {
            std::reverse(hole.begin(), hole.end());
        }
        size_t rightmost = 0;
        for (size_t index = 1; index < hole.size(); index++) {
            if (hole[index].x > hole[rightmost].x) {
                rightmost = index;
            }
        }
        Point from = hole[rightmost];
        std::vector<std::vector<Point> > rings = {merged, hole};
        size_t best = merged.size();
        double bestDistance = 0;
        for (size_t index = 0; index < merged.size(); index++) {
            const Point &to = merged[index];
            if (!visible(from, to, rings)) {
                continue;
            }
            double dx = to.x - from.x, dy = to.y - from.y;
            double distance = dx * dx + dy * dy;
            if (best == merged.size() || distance < bestDistance) {
                best = index;
                bestDistance = distance;
            }
        }
        if (best == merged.size()) {
            continue;
        }
        std::vector<Point> spliced;
        for (size_t index = 0; index <= best; index++) {
            spliced.push_back(merged[index]);
        }
        for (size_t step = 0; step <= hole.size(); step++) {
            spliced.push_back(hole[(rightmost + step) % hole.size()]);
        }
        spliced.push_back(merged[best]);
        for (size_t index = best + 1; index < merged.size(); index++) {
            spliced.push_back(merged[index]);
        }
        merged = spliced;
    }
    return merged;
}

std::vector<Point> removeCollinear(const std::vector<Point> &polygon)
{
    std::vector<Point> result;
    size_t count = polygon.size();
    for (size_t index = 0; index < count; index++) {
        const Point &previous = polygon[(index + count - 1) % count];
        const Point &current = polygon[index];
        const Point &next = polygon[(index + 1) % count];
        if (std::fabs(cross(previous, current, next)) > 1e-9) {
            result.push_back(current);
        }
    }
    return result;
}

std::vector<std::vector<Point> > mergeConvex(std::vector<std::vector<Point> > pieces)
{
    bool merged = true;
    while (merged) {
        merged = false;
        for (size_t first = 0; first < pieces.size() && !merged; first++) {
            for (size_t second = first + 1; second < pieces.size() && !merged; second++) {
                const std::vector<Point> &p = pieces[first];
                const std::vector<Point> &q = pieces[second];
                for (size_t i = 0; i < p.size() && !merged; i++) {
                    const Point &u = p[i];
                    const Point &v = p[(i + 1) % p.size()];
                    for (size_t j = 0; j < q.size() && !merged; j++) {
                        const Point &qu = q[j];
                        const Point &qv = q[(j + 1) % q.size()];
                        if (qu.x != v.x || qu.y != v.y || qv.x != u.x || qv.y != u.y) {
                            continue;
                        }
                        std::vector<Point> combined;
                        for (size_t k = 0; k < p.size(); k++) {
                            combined.push_back(p[(i + 1 + k) % p.size()]);
                        }
                        for (size_t k = 2; k < q.size(); k++) {
                            combined.push_back(q[(j + k) % q.size()]);
                        }
                        if (combined.size() <= REVENANT_OUTLINE_MAX_VERTICES && isConvex(combined)) {
                            pieces[first] = combined;
                            pieces.erase(pieces.begin() + (long)second);
                            merged = true;
                        }
                    }
                }
            }
        }
    }
    return pieces;
}

}

std::vector<std::vector<RevenantSKPoint> > RevenantSKConvexPieces(const std::vector<float> &alpha, int width, int height, float threshold, double simplifyTolerance)
{
    Grid grid = {alpha, width, height, threshold};
    std::vector<std::vector<Point> > loops = contours(grid);
    std::vector<std::vector<Point> > simplifiedLoops;
    for (const std::vector<Point> &loop : loops) {
        std::vector<Point> simplified = simplifyClosed(loop, simplifyTolerance);
        if (simplified.size() >= 3) {
            simplifiedLoops.push_back(simplified);
        }
    }
    std::vector<std::vector<Point> > outers;
    std::vector<std::vector<Point> > holes;
    if (!simplifiedLoops.empty()) {
        double largest = 0;
        for (const std::vector<Point> &loop : simplifiedLoops) {
            if (std::fabs(signedArea(loop)) > std::fabs(largest)) {
                largest = signedArea(loop);
            }
        }
        for (const std::vector<Point> &loop : simplifiedLoops) {
            if ((signedArea(loop) > 0) == (largest > 0)) {
                outers.push_back(loop);
            } else {
                holes.push_back(loop);
            }
        }
    }

    std::vector<std::vector<Point> > pieces;
    for (const std::vector<Point> &outer : outers) {
        std::vector<std::vector<Point> > ownHoles;
        for (const std::vector<Point> &hole : holes) {
            Point probe = hole[0];
            bool inside = false;
            size_t count = outer.size();
            for (size_t i = 0, j = count - 1; i < count; j = i++) {
                if ((outer[i].y > probe.y) != (outer[j].y > probe.y) &&
                    probe.x < (outer[j].x - outer[i].x) * (probe.y - outer[i].y) / (outer[j].y - outer[i].y) + outer[i].x) {
                    inside = !inside;
                }
            }
            if (inside) {
                ownHoles.push_back(hole);
            }
        }
        std::vector<Point> merged = bridgeHoles(outer, ownHoles);
        std::vector<std::vector<Point> > triangles = triangulate(merged);
        for (const std::vector<Point> &triangle : triangles) {
            pieces.push_back(triangle);
        }
    }
    std::vector<std::vector<Point> > result;
    for (const std::vector<Point> &piece : mergeConvex(pieces)) {
        std::vector<Point> cleaned = removeCollinear(piece);
        if (cleaned.size() >= 3 && std::fabs(signedArea(cleaned)) > 1e-6) {
            result.push_back(cleaned);
        }
    }
    return result;
}
