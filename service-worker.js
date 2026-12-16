self.addEventListener("push", event => {
  let data = {};
  try { data = event.data ? event.data.json() : {}; }
  catch (_) { data = { body: event.data ? event.data.text() : "" }; }
  event.waitUntil(self.registration.showNotification(String(data.title || "Connectify"), {
    body: String(data.body || "You have a new update."),
    icon: "./connectify-icon.svg",
    badge: "./connectify-icon.svg",
    tag: data.tag ? String(data.tag) : "connectify-update",
    renotify: Boolean(data.renotify),
    data: { url: data.url || "./" }
  }));
});
self.addEventListener("notificationclick", event => {
  event.notification.close();
  const target = new URL(event.notification.data?.url || "./", self.location.origin);
  const basePath = new URL("./", self.registration.scope).pathname;
  if (target.origin !== self.location.origin || !target.pathname.startsWith(basePath)) target.href = self.registration.scope;
  event.waitUntil((async () => {
    const windows = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    for (const client of windows) {
      if (client.url.startsWith(self.registration.scope) && "focus" in client) {
        await client.navigate(target.href);
        return client.focus();
      }
    }
    if (self.clients.openWindow) return self.clients.openWindow(target.href);
  })());
});