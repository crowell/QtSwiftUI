#pragma once
#include "CanvasBlur.hpp"
#include <QGraphicsEffect>
#include <QPainter>
#include <cmath>

class ViewBlur final : public QGraphicsEffect {
public:
    void configure(double value, bool isOpaque) {
        if (radius == value && opaque == isOpaque) return;
        radius = value;
        opaque = isOpaque;
        cachedResult = QImage();
        updateBoundingRect();
        update();
    }
protected:
    QRectF boundingRectFor(const QRectF &rect) const override {
        const qreal margin = std::ceil(3.5 * radius);
        return rect.adjusted(-margin, -margin, margin, margin);
    }
    void sourceChanged(ChangeFlags flags) override {
        if (flags & (SourceAttached | SourceDetached | SourceBoundingRectChanged | SourceInvalidated)) {
            cachedResult = QImage();
        }
        QGraphicsEffect::sourceChanged(flags);
    }
    void draw(QPainter *painter) override {
        if (!(radius > 0)) {
            drawSource(painter);
            return;
        }
        const qreal dpr = painter->device() ? painter->device()->devicePixelRatioF() : 1.0;
        const auto rect = sourceBoundingRect(Qt::LogicalCoordinates);
        if (!cachedResult.isNull() && cachedRect == rect && cachedScale == dpr) {
            painter->drawImage(cachedOffset, cachedResult);
            return;
        }
        QPoint offset;
        const auto source = sourcePixmap(Qt::LogicalCoordinates, &offset, PadToEffectiveBoundingRect);
        if (source.isNull()) return;
        const qreal scale = source.devicePixelRatio();
        auto result = gaussianBlur(source.toImage(), {radius, opaque ? 1u : 0u, 0}, scale);
        result.setDevicePixelRatio(scale);
        cachedResult = std::move(result);
        cachedOffset = offset;
        cachedRect = rect;
        cachedScale = scale;
        painter->drawImage(cachedOffset, cachedResult);
    }
private:
    double radius = 0;
    bool opaque = false;
    QImage cachedResult;
    QPoint cachedOffset;
    QRectF cachedRect;
    qreal cachedScale = 0;
};
