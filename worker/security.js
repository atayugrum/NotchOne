// What a browser may do on the site's pages: run and load only what the site itself serves.
// The hash is the one inline script in the pages' <head>, `document.documentElement.classList.add("js")`;
// change it there and the page loses its "js" class until the hash is changed here too.
// Inline styles stay allowed: the shader adds its own <style> and the pages use style="--v:80".
const policy = [
  "default-src 'none'",
  "script-src 'self' 'sha256-qOhFsq0QMV2REqNwk5hGH5bZE9SkX6gt6yeyKdYPv+U='",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data:",
  "font-src 'self'",
  "connect-src 'self'",
  "base-uri 'none'",
  "form-action 'none'",
  "frame-ancestors 'none'",
].join("; ");

const headers = {
  "Strict-Transport-Security": "max-age=31536000",
  "X-Content-Type-Options": "nosniff",
  "Referrer-Policy": "strict-origin-when-cross-origin",
  "Permissions-Policy": "camera=(), microphone=(), geolocation=()",
};

export function secured(response) {
  const result = new Response(response.body, response);
  // What a response sets for itself (the panel does) stays.
  const add = (name, value) => { if (!result.headers.has(name)) result.headers.set(name, value); };
  for (const [name, value] of Object.entries(headers)) add(name, value);
  if (response.headers.get("content-type")?.startsWith("text/html")) {
    add("Content-Security-Policy", policy);
    add("X-Frame-Options", "DENY");
  }
  return result;
}
