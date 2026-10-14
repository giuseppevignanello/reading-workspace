export class ApiError extends Error {
  status: number;
  current: unknown;
  constructor(message: string, status: number, current?: unknown) {
    super(message);
    this.status = status;
    this.current = current;
  }
}
export async function api<T>(
  path: string,
  method = "GET",
  data?: unknown,
): Promise<T> {
  if (method !== "GET")
    await fetch("/sanctum/csrf-cookie", {
      credentials: "include",
      headers: { Accept: "application/json" },
    });
  const xsrf = document.cookie
    .split("; ")
    .find((x) => x.startsWith("XSRF-TOKEN="))
    ?.split("=")
    .slice(1)
    .join("=");
  const headers: Record<string, string> = {
    Accept: "application/json",
    "X-Requested-With": "XMLHttpRequest",
  };
  if (xsrf) headers["X-XSRF-TOKEN"] = decodeURIComponent(xsrf);
  if (data && !(data instanceof FormData))
    headers["Content-Type"] = "application/json";
  const response = await fetch("/api/v1/" + path, {
    method,
    credentials: "include",
    headers,
    body:
      data instanceof FormData ? data : data ? JSON.stringify(data) : undefined,
  });
  if (response.status === 204) return undefined as T;
  const body = await response.json();
  if (!response.ok)
    throw new ApiError(
      body.errors
        ? Object.values(body.errors).flat().join(" ")
        : (body.message ?? "Request failed."),
      response.status,
      body.current,
    );
  return body;
}
