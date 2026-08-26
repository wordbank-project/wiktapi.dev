import type { NitroErrorHandler } from "nitro/types";

/**
 * Adds the `/v1/**` CORS header to error responses too.
 *
 * `routeRules` in nitro.config.ts sets `access-control-allow-origin` for
 * successful responses, but Nitro's built-in error handler builds its own
 * headers object from scratch and never consults routeRules — so a 404/400
 * (e.g. a word not found) comes back with no CORS header at all, which a
 * browser then reports as a CORS failure instead of the real status code.
 * This wraps the default handler's response and merges the header back in.
 */
const errorHandler: NitroErrorHandler = async (error, event, { defaultHandler }) => {
  const response = await defaultHandler(error, event);
  const headers = {
    ...response.headers,
    "access-control-allow-origin": "*",
  };
  const body = typeof response.body === "string" ? response.body : JSON.stringify(response.body);
  return new Response(body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
};

export default errorHandler;
