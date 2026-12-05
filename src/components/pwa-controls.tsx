"use client";

import { useEffect, useState, useSyncExternalStore } from "react";

type InstallPromptEvent = Event & {
  prompt: () => Promise<void>;
  userChoice: Promise<{ outcome: "accepted" | "dismissed"; platform: string }>;
};

const standaloneQuery = "(display-mode: standalone)";

function subscribeToInstallState(onChange: () => void): () => void {
  const mediaQuery = window.matchMedia(standaloneQuery);
  mediaQuery.addEventListener("change", onChange);
  window.addEventListener("appinstalled", onChange);

  return () => {
    mediaQuery.removeEventListener("change", onChange);
    window.removeEventListener("appinstalled", onChange);
  };
}

function getInstallStateSnapshot(): boolean {
  const legacyNavigator = navigator as Navigator & { standalone?: boolean };
  return window.matchMedia(standaloneQuery).matches || Boolean(legacyNavigator.standalone);
}

function getServerInstallStateSnapshot(): boolean {
  return false;
}

function getIsIosSnapshot(): boolean {
  return /iphone|ipad|ipod/i.test(navigator.userAgent) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
}

function getServerIsIosSnapshot(): boolean {
  return false;
}

export function PwaControls() {
  const [installPrompt, setInstallPrompt] = useState<InstallPromptEvent | null>(null);
  const [message, setMessage] = useState("");
  const isInstalled = useSyncExternalStore(
    subscribeToInstallState,
    getInstallStateSnapshot,
    getServerInstallStateSnapshot,
  );
  const isIos = useSyncExternalStore(
    () => () => undefined,
    getIsIosSnapshot,
    getServerIsIosSnapshot,
  );

  useEffect(() => {
    if (!("serviceWorker" in navigator)) return;

    void navigator.serviceWorker.register("/sw.js").catch(() => {
      setMessage("Offline support could not start in this browser.");
    });

    const handleInstallPrompt = (event: Event) => {
      event.preventDefault();
      setInstallPrompt(event as InstallPromptEvent);
    };

    window.addEventListener("beforeinstallprompt", handleInstallPrompt);
    return () => window.removeEventListener("beforeinstallprompt", handleInstallPrompt);
  }, []);

  async function handleInstall() {
    if (!installPrompt) return;

    try {
      await installPrompt.prompt();
      const choice = await installPrompt.userChoice;
      setMessage(
        choice.outcome === "accepted"
          ? "Class Clock is being installed."
          : "Installation was cancelled. You can try again later.",
      );
    } catch {
      setMessage("The browser could not start installation. Try its menu instead.");
    } finally {
      setInstallPrompt(null);
    }
  }

  if (isInstalled) return null;

  const canPromptInstall = installPrompt !== null;
  const showIosHelp = isIos && !canPromptInstall;

  if (!canPromptInstall && !showIosHelp && !message) return null;

  return (
    <aside className="pwa-controls" aria-label="Class Clock installation">
      <details className="pwa-install">
        <summary>Use Class Clock as an app</summary>
        <div className="pwa-install-content">
          {canPromptInstall ? (
            <>
              <p>Install Class Clock on this device for a focused, app-like experience.</p>
              <button type="button" onClick={handleInstall}>Install Class Clock</button>
            </>
          ) : showIosHelp ? (
            <p>On iPhone or iPad, tap Share in Safari, then choose “Add to Home Screen”.</p>
          ) : (
            <p>Use your browser menu and choose “Install app” or “Add to Home Screen” when available.</p>
          )}
          {message ? <p role="status">{message}</p> : null}
        </div>
      </details>
    </aside>
  );
}
