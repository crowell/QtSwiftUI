#include "QtBridge.h"
#include "RasterWidget.hpp"
#include <QPainter>
#include <QVariant>
#include <algorithm>
#include <array>

namespace {
// Cap insets are measured in points. Preserve their proportions if the destination
// is smaller than the two caps together.
std::array<double, 4> cuts(double length, double before, double after) {
    const double total = before + after;
    const double factor = total > length ? length / total : 1;
    return {0, before * factor, length - after * factor, length};
}

QImage readPixels(const unsigned char *bytes, int width, int height, qsizetype stride, int alpha, bool little) {
    // CGImageAlphaInfo's first/last component is in word order for a 32-bit pixel.
    if (!little && (alpha == 0 || alpha == 1 || alpha == 3)) {
        const auto format = alpha == 0 ? QImage::Format_RGB888 :
                            alpha == 1 ? QImage::Format_RGBA8888_Premultiplied : QImage::Format_RGBA8888;
        return QImage(bytes, width, height, stride, format).copy();
    }
    const bool first = alpha == 2 || alpha == 4 || alpha == 6;
    const bool padding = alpha == 5 || alpha == 6;
    QImage result(width, height, alpha == 1 || alpha == 2 ? QImage::Format_ARGB32_Premultiplied : QImage::Format_ARGB32);
    if (result.isNull()) return result;
    const int red = first ? 1 : 0;
    for (int y = 0; y < height; ++y) {
        const auto *pixel = bytes + y * stride;
        auto *row = reinterpret_cast<QRgb *>(result.scanLine(y));
        for (int x = 0; x < width; ++x, pixel += 4) {
            auto component = [&](int i) { return pixel[little ? 3 - i : i]; };
            row[x] = qRgba(component(red), component(red + 1), component(red + 2), padding ? 255 : component(first ? 0 : 3));
        }
    }
    return result;
}
}

RasterContent::RasterContent(QSRasterImage source)
    : image(readPixels(source.bytes, source.width, source.height, source.stride, source.alpha, source.little)),
      caps(source.left, source.top, source.right, source.bottom), scale(source.scale),
      tile(source.tile), smooth(source.smooth) {
    // SwiftUI.Image.Orientation raw values, including the two transposed orientations.
    switch (source.orientation) {
    case 1: image = image.mirrored(true, false); break;
    case 2: image = image.mirrored(true, true); break;
    case 3: image = image.mirrored(false, true); break;
    case 4: image = image.transformed(QTransform().rotate(-90)); break;
    case 5: image = image.transformed(QTransform().rotate(90)).mirrored(true, false); break;
    case 6: image = image.transformed(QTransform().rotate(90)); break;
    case 7: image = image.transformed(QTransform().rotate(-90)).mirrored(true, false); break;
    }
}

void qs_raster_image(QSWidget w, QSRasterImage source) {
    auto *view = static_cast<RasterWidget *>(w);
    view->content = RasterContent(source);
    view->update();
}

void qs_raster_rgba(QSWidget w, const unsigned char *bytes, int width, int height, int fit, int bgra) {
    auto *view = static_cast<RasterWidget *>(w);
    view->content = RasterContent();
    view->content.fit = fit;
    if (bytes && width > 0 && height > 0) {
        const auto format = bgra ? QImage::Format_RGB32 : QImage::Format_RGBA8888;
        view->content.image = QImage(bytes, width, height, static_cast<qsizetype>(width) * 4, format).copy();
    }
    view->update();
}

void RasterWidget::paintEvent(QPaintEvent *) {
    QPainter painter(this);
    draw(painter);
}

void RasterWidget::draw(QPainter &painter) const {
    if (opacity <= 0.0) return;
    painter.save();
    if (opacity < 1.0) painter.setOpacity(painter.opacity() * opacity);
    painter.translate(property("qsFraction").toPointF());
    content.draw(painter, property("qsSize").toSizeF());
    painter.restore();
}

void RasterContent::draw(QPainter &painter, QSizeF size) const {
    if (image.isNull() || size.isEmpty()) return;
    painter.setRenderHint(QPainter::SmoothPixmapTransform, smooth);
    if (caps.isNull() && !tile) {
        if (fit == 1 || fit == 2) {
            const double iw = image.width(), ih = image.height();
            const double sw = size.width() / iw, sh = size.height() / ih;
            const double k = (fit == 2) ? std::max(sw, sh) : std::min(sw, sh);
            const double dw = iw * k, dh = ih * k;
            const QRectF dst((size.width() - dw) * 0.5, (size.height() - dh) * 0.5, dw, dh);
            painter.save();
            painter.setClipRect(QRectF(QPointF(), size));
            painter.drawImage(dst, image);
            painter.restore();
            return;
        }
        painter.drawImage(QRectF(QPointF(), size), image);
        return;
    }
    const auto sx = cuts(image.width(), caps.left() * scale, caps.right() * scale);
    const auto sy = cuts(image.height(), caps.top() * scale, caps.bottom() * scale);
    const auto dx = cuts(size.width(), sx[1] / scale, (sx[3] - sx[2]) / scale);
    const auto dy = cuts(size.height(), sy[1] / scale, (sy[3] - sy[2]) / scale);
    for (int y = 0; y < 3; ++y) {
        for (int x = 0; x < 3; ++x) {
            const QRectF src(sx[x], sy[y], sx[x+1] - sx[x], sy[y+1] - sy[y]);
            const QRectF dst(dx[x], dy[y], dx[x+1] - dx[x], dy[y+1] - dy[y]);
            if (src.isEmpty() || dst.isEmpty()) continue;
            if (!tile || (x != 1 && y != 1)) {
                painter.drawImage(dst, image, src);
            } else {
                const QImage patch = image.copy(src.toRect());
                if (patch.isNull()) continue;
                QBrush brush(patch);
                QTransform transform;
                transform.translate(dst.x(), dst.y());
                transform.scale((x == 1 ? src.width() / scale : dst.width()) / patch.width(),
                                (y == 1 ? src.height() / scale : dst.height()) / patch.height());
                brush.setTransform(transform);
                painter.fillRect(dst, brush);
            }
        }
    }
}
