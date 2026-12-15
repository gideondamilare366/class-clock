"use client";

import { useRef, type ButtonHTMLAttributes, type PointerEvent } from "react";

type MagneticButtonProps = ButtonHTMLAttributes<HTMLButtonElement>;

function clamp(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, value));
}

export function MagneticButton({ className = "", onPointerMove, onPointerLeave, onPointerCancel, ...props }: MagneticButtonProps) {
  const ref = useRef<HTMLButtonElement>(null);

  function reset() {
    if (!ref.current) return;
    ref.current.style.translate = "0px 0px";
    ref.current.style.transition = "translate 220ms cubic-bezier(.2,.75,.25,1)";
  }

  function move(event: PointerEvent<HTMLButtonElement>) {
    onPointerMove?.(event);
    if (event.pointerType === "touch" || window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      reset();
      return;
    }
    const button = ref.current;
    if (!button || button.disabled) return;
    const bounds = button.getBoundingClientRect();
    const x = clamp((event.clientX - (bounds.left + bounds.width / 2)) * 0.14, -7, 7);
    const y = clamp((event.clientY - (bounds.top + bounds.height / 2)) * 0.14, -7, 7);
    button.style.transition = "translate 70ms linear";
    button.style.translate = `${x.toFixed(2)}px ${y.toFixed(2)}px`;
  }

  function leave(event: PointerEvent<HTMLButtonElement>) {
    reset();
    onPointerLeave?.(event);
  }

  function cancel(event: PointerEvent<HTMLButtonElement>) {
    reset();
    onPointerCancel?.(event);
  }

  return <button {...props} ref={ref} className={`magnetic-button ${className}`.trim()} onPointerMove={move} onPointerLeave={leave} onPointerCancel={cancel} />;
}
