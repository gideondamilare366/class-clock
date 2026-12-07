"use client";

import { useRef, type ButtonHTMLAttributes, type PointerEvent } from "react";

type MagneticButtonProps = ButtonHTMLAttributes<HTMLButtonElement>;

const MAX_OFFSET = 7;
const STRENGTH = 0.14;

function clamp(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}

/**
 * A restrained pointer-follow effect for primary actions.
 * Touch input and reduced-motion preferences intentionally remain static.
 */
export function MagneticButton({
  className = "",
  onPointerMove,
  onPointerLeave,
  onPointerCancel,
  ...buttonProps
}: MagneticButtonProps) {
  const buttonRef = useRef<HTMLButtonElement>(null);

  function resetPosition() {
    const button = buttonRef.current;
    if (!button) return;

    button.style.translate = "0px 0px";
    button.style.transition = "translate 220ms cubic-bezier(.2,.75,.25,1)";
  }

  function handlePointerMove(event: PointerEvent<HTMLButtonElement>) {
    onPointerMove?.(event);

    if (event.pointerType === "touch" || window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      resetPosition();
      return;
    }

    const button = buttonRef.current;
    if (!button || button.disabled) return;

    const bounds = button.getBoundingClientRect();
    const offsetX = clamp((event.clientX - (bounds.left + bounds.width / 2)) * STRENGTH, -MAX_OFFSET, MAX_OFFSET);
    const offsetY = clamp((event.clientY - (bounds.top + bounds.height / 2)) * STRENGTH, -MAX_OFFSET, MAX_OFFSET);

    button.style.transition = "translate 70ms linear";
    button.style.translate = `${offsetX.toFixed(2)}px ${offsetY.toFixed(2)}px`;
  }

  function handlePointerLeave(event: PointerEvent<HTMLButtonElement>) {
    resetPosition();
    onPointerLeave?.(event);
  }

  function handlePointerCancel(event: PointerEvent<HTMLButtonElement>) {
    resetPosition();
    onPointerCancel?.(event);
  }

  return (
    <button
      {...buttonProps}
      ref={buttonRef}
      className={`magnetic-button ${className}`.trim()}
      onPointerMove={handlePointerMove}
      onPointerLeave={handlePointerLeave}
      onPointerCancel={handlePointerCancel}
    />
  );
}
