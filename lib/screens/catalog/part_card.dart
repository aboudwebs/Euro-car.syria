// One part in the catalog list, plus helpers shared with the part details screen.

import 'package:flutter/material.dart' hide Text;

import '../../core/format.dart';
import '../../core/labels.dart';
import '../../core/models.dart';
import '../../state/app_state.dart';
import '../../theme/palette.dart';
import '../../widgets/feedback.dart';
import '../../widgets/inputs.dart';
import '../../widgets/panel.dart';
import '../../widgets/part_image.dart';
import '../../widgets/part_plate.dart';
import '../../widgets/pickers.dart';
import '../../widgets/tx.dart';

/// Adds one unit of [part] to the cart and explains it when that is not possible (out of stock, limit reached).
void addPartToCart(BuildContext context, Part part) {
  final String? problem = AppScope.read(context).addToCart(part);
  if (problem != null) {
    showSnack(context, problem);
  }
}

/// Adds one unit of [part] to the cart and navigates straight to the cart checkout tab.
void buyPartNow(BuildContext context, Part part) {
  final AppState state = AppScope.read(context);
  if (state.isGuest) {
    state.exitGuestSession();
    Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
    return;
  }
  final String? problem = state.addToCart(part);
  if (problem != null) {
    showSnack(context, problem);
    return;
  }
  state.selectTab(tabCart);
  Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
}

/// "model · years" for a part, or an empty text when the catalog has no fitment data for it.
String partFitText(Part part) {
  final List<String> pieces = <String>[];
  if (part.model.isNotEmpty) {
    pieces.add(part.model);
  }
  if (part.years.isNotEmpty) {
    pieces.add(part.years);
  }
  return pieces.join(' · ');
}

class PartCard extends StatelessWidget {
  const PartCard({
    super.key,
    required this.part,
    required this.onOpen,
    required this.onRequest,
  });

  final Part part;

  /// Opens the details of the part.
  final VoidCallback onOpen;

  /// Opens a special request for the part (shown when it is out of stock).
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    final Palette p = Palette.of(context);
    final AppState state = AppScope.of(context);
    final int qty = state.qtyInCart(part.id);
    final String fit = partFitText(part);
    final String? imageUrl = part.image;

    // Brand, name and number. A photo uploaded in the admin dashboard sits beside them as a thumbnail.
    final Widget info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text(
                part.displayBrand,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: p.primary, fontSize: 12.5, fontWeight: FontWeight.w500),
              ),
            ),
            if (part.inStock && part.lowStock)
              const StatusChip(label: 'كمية محدودة', tone: StatusTone.waiting),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          part.displayName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: p.text,
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            PartNumberPlate(number: part.pn),
            if (fit.isNotEmpty) Text(fit, style: TextStyle(color: p.muted, fontSize: 12.5)),
          ],
        ),
      ],
    );

    return Panel(
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (imageUrl != null && isShowableImageUrl(imageUrl))
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                PartImage(url: imageUrl, size: 96, radius: 16),
                const SizedBox(width: 14),
                Expanded(child: info),
              ],
            )
          else
            info,
          const SizedBox(height: 15),
          Divider(height: 1, color: p.line),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(
                child: Text(
                  formatUsd(part.price),
                  style: TextStyle(
                    color: p.text,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              _action(context, state, qty),
            ],
          ),
        ],
      ),
    );
  }

  Widget _action(BuildContext context, AppState state, int qty) {
    if (state.isGuest && !part.inStock) {
      return PrimaryButton(
        label: 'اطلب الآن',
        icon: Icons.travel_explore_rounded,
        onPressed: () {
          state.exitGuestSession();
          Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
        },
        compact: true,
      );
    }
    if (!part.inStock) {
      return SecondaryButton(
        label: 'غير متوفرة — اطلبها',
        onPressed: onRequest,
        compact: true,
      );
    }
    if (state.isGuest || qty <= 0) {
      final Palette p = Palette.of(context);
      final VoidCallback onAdd = state.isGuest
          ? () {
              state.exitGuestSession();
              Navigator.of(context).popUntil((Route<dynamic> route) => route.isFirst);
            }
          : () => addPartToCart(context, part);
      void onBuy() => buyPartNow(context, part);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            height: 38,
            child: OutlinedButton.icon(
              onPressed: onAdd,
              style: OutlinedButton.styleFrom(
                backgroundColor: p.accent.withValues(alpha: p.isDark ? 0.14 : 0.08),
                foregroundColor: p.primary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                side: BorderSide(color: p.accent.withValues(alpha: 0.35)),
              ),
              icon: const Icon(Icons.add_shopping_cart_rounded, size: 15),
              label: const Text(
                'إضافة للسلة',
                style: TextStyle(fontFamily: appFont, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            height: 38,
            child: FilledButton(
              onPressed: onBuy,
              style: FilledButton.styleFrom(
                backgroundColor: p.accent,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
              ),
              child: const Text(
                'شراء',
                style: TextStyle(fontFamily: appFont, fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      );
    }
    return QuantityStepper(
      quantity: qty,
      onIncrement: qty < part.maxOrderQty ? () => addPartToCart(context, part) : null,
      onDecrement: () => state.decrementCart(part.id),
    );
  }
}
