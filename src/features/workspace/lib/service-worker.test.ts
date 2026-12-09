import { readFileSync } from "node:fs";
import { runInNewContext } from "node:vm";
import { describe, expect, it, vi } from "vitest";

type ServiceWorkerEvent = {
  request: {
    method: string;
    mode: string;
    url: string;
  };
  waitUntil: (promise: Promise<unknown>) => void;
  respondWith: (promise: Promise<unknown>) => void;
};

function createServiceWorkerHarness(fetchImplementation: typeof fetch = fetch) {
  const listeners = new Map<string, (event: ServiceWorkerEvent) => void>();
  const entries = new Map<string, unknown>();
  const cache = {
    addAll: vi.fn(async (paths: string[]) => {
      paths.forEach((path) => entries.set(path, { cachedPath: path }));
    }),
    match: vi.fn(async (request: string | { url: string }) => {
      const key = typeof request === "string" ? request : new URL(request.url).pathname;
      return entries.get(key);
    }),
    put: vi.fn(async (request: string | { url: string }, response: Response) => {
      const key = typeof request === "string" ? request : new URL(request.url).pathname;
      entries.set(key, response);
    }),
  };
  const cachesApi = {
    open: vi.fn(async () => cache),
    keys: vi.fn(async () => ["class-clock-static-v1"]),
    delete: vi.fn(async () => true),
  };
  const selfApi = {
    location: { origin: "https://classclock.test" },
    registration: { showNotification: vi.fn(async () => undefined) },
    clients: { claim: vi.fn(async () => undefined) },
    skipWaiting: vi.fn(async () => undefined),
    addEventListener: vi.fn((name: string, callback: (event: ServiceWorkerEvent) => void) => {
      listeners.set(name, callback);
    }),
  };
  const source = readFileSync("public/sw.js", "utf8");

  runInNewContext(source, {
    self: selfApi,
    caches: cachesApi,
    fetch: fetchImplementation,
    URL,
    Response,
  });

  return { listeners, entries, cache, cachesApi, selfApi };
}

function createEvent(request: ServiceWorkerEvent["request"]) {
  let pending: Promise<unknown> | undefined;
  return {
    request,
    waitUntil(promise: Promise<unknown>) {
      pending = promise;
    },
    respondWith(promise: Promise<unknown>) {
      pending = promise;
    },
    get pending() {
      return pending;
    },
  };
}

describe("Class Clock service worker", () => {
  it("pre-caches the offline page, manifest, and original app icons", async () => {
    const harness = createServiceWorkerHarness();
    const event = createEvent({ method: "GET", mode: "navigate", url: "https://classclock.test/" });

    harness.listeners.get("install")?.(event);
    await event.pending;

    expect(harness.cache.addAll).toHaveBeenCalledWith(
      expect.arrayContaining([
        "/offline.html",
        "/manifest.webmanifest",
        "/icons/class-clock-192.png",
        "/icons/class-clock-512.png",
      ]),
    );
    expect(harness.selfApi.skipWaiting).toHaveBeenCalledOnce();
  });

  it("caches a successful home-page visit for offline return visits", async () => {
    const networkResponse = new Response("<main>Class Clock</main>", { status: 200 });
    const harness = createServiceWorkerHarness(vi.fn(async () => networkResponse));
    const event = createEvent({ method: "GET", mode: "navigate", url: "https://classclock.test/" });

    harness.listeners.get("fetch")?.(event);
    const response = await event.pending as Response;

    expect(response.status).toBe(200);
    expect(harness.cache.put).toHaveBeenCalledWith("/", expect.any(Response));
  });

  it("returns the cached home page when a navigation request is offline", async () => {
    const harness = createServiceWorkerHarness(vi.fn(async () => {
      throw new Error("Network unavailable");
    }));
    const cachedHome = new Response("<main>Saved Class Clock shell</main>", { status: 200 });
    harness.entries.set("/", cachedHome);
    const event = createEvent({ method: "GET", mode: "navigate", url: "https://classclock.test/" });

    harness.listeners.get("fetch")?.(event);
    const response = await event.pending as Response;

    expect(await response.text()).toContain("Saved Class Clock shell");
  });

  it("displays a server-delivered class reminder through the service worker", async () => {
    const harness = createServiceWorkerHarness();
    const event = {
      ...createEvent({ method: "POST", mode: "cors", url: "https://classclock.test/" }),
      data: { json: () => ({
        title: "Class in 30 minutes: COS 201",
        body: "Your class starts soon.",
        url: "/",
        tag: "class-clock-reminder-123",
      }) },
    };

    harness.listeners.get("push")?.(event);
    await event.pending;

    expect(harness.selfApi.registration.showNotification).toHaveBeenCalledWith(
      "Class in 30 minutes: COS 201",
      expect.objectContaining({
        body: "Your class starts soon.",
        tag: "class-clock-reminder-123",
        data: { url: "/" },
      }),
    );
  });

  it("does not intercept API or authentication requests", () => {
    const harness = createServiceWorkerHarness();
    const apiEvent = createEvent({ method: "GET", mode: "cors", url: "https://classclock.test/api/courses" });
    const authEvent = createEvent({ method: "GET", mode: "cors", url: "https://classclock.test/auth/callback" });

    harness.listeners.get("fetch")?.(apiEvent);
    harness.listeners.get("fetch")?.(authEvent);

    expect(apiEvent.pending).toBeUndefined();
    expect(authEvent.pending).toBeUndefined();
  });

  it("does not intercept cross-origin requests", () => {
    const harness = createServiceWorkerHarness();
    const event = createEvent({ method: "GET", mode: "cors", url: "https://example.com/script.js" });

    harness.listeners.get("fetch")?.(event);

    expect(event.pending).toBeUndefined();
  });
});
