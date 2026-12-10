import type { NextRequest } from "next/server";
import { servePublicHtmlFor } from "@/lib/serve-html";
import { currentSurface } from "@/lib/surface";

export async function GET(req: NextRequest) {
  const surface = currentSurface(req.headers.get("host"));
  return servePublicHtmlFor(surface, ["index.html"], {
    headers: { "X-Robots-Tag": "noindex" },
    overrides: { title: `Link a Roku | ${surface.name}`, url: `${surface.url}/roku` },
  });
}
