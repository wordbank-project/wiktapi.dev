import type { NitroErrorHandler } from "nitro/types";

/**
 * Adds the CORS header of the `/v1` routes to error responses too.
 *
 * @remarks
 * `routeRules` in nitro.config.ts only covers successful responses: Nitro's default error
 * handler builds its own headers. Without this, a browser reports a 404 (e.g. a word not
 * found) as a CORS failure instead of showing the real status code.
 *
 * @param error - The error to respond to.
 * @param event - The request that failed.
 * @param context - Holds Nitro's `defaultHandler`, which builds the response.
 * @returns The default error response, with the CORS header added.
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
