import { NextResponse } from "next/server";
import { createClient } from "@/lib/supabase/server";
import { EMPTY_WORKSPACE } from "@/features/workspace/types";
import { isWorkspaceData } from "@/features/workspace/lib/workspace-storage";
import type { Json } from "@/types/database.types";
import { isSameOrigin, readBoundedJsonBody } from "@/lib/security/request-validation";

export const dynamic = "force-dynamic";

const MAX_WORKSPACE_BYTES = 240 * 1024;
const PRIVATE_HEADERS = { "Cache-Control": "private, no-store" };

async function getAuthenticatedUserId() {
  const supabase = await createClient();
  // getUser verifies the session with Supabase Auth rather than relying only on
  // locally verified JWT claims for this read/write endpoint.
  const { data, error } = await supabase.auth.getUser();
  const userId = data.user?.id;

  if (error || typeof userId !== "string" || userId.length === 0) {
    return { supabase, userId: null };
  }

  return { supabase, userId };
}

export async function GET() {
  const { supabase, userId } = await getAuthenticatedUserId();

  if (!userId) {
    return NextResponse.json({ error: "Authentication required." }, { status: 401, headers: PRIVATE_HEADERS });
  }

  const { data, error } = await supabase
    .from("student_workspace_data")
    .select("workspace_data")
    .eq("user_id", userId)
    .maybeSingle();

  if (error) {
    return NextResponse.json({ error: "Unable to load your workspace." }, { status: 500, headers: PRIVATE_HEADERS });
  }

  if (!data) {
    return NextResponse.json(
      { workspace: EMPTY_WORKSPACE, exists: false },
      { headers: PRIVATE_HEADERS },
    );
  }

  if (!isWorkspaceData(data.workspace_data)) {
    // Do not silently replace a corrupt or incompatible cloud snapshot with an
    // empty workspace. The client must stop and preserve the stored row so a
    // recovery path can be applied without destroying student data.
    return NextResponse.json(
      { error: "Your saved workspace failed integrity checks. No data has been changed." },
      { status: 500, headers: PRIVATE_HEADERS },
    );
  }

  return NextResponse.json(
    { workspace: data.workspace_data, exists: true },
    { headers: PRIVATE_HEADERS },
  );
}

export async function PUT(request: Request) {
  const origin = request.headers.get("origin");
  if (!isSameOrigin(origin, request.url)) {
    return NextResponse.json({ error: "Cross-origin requests are not allowed." }, { status: 403, headers: PRIVATE_HEADERS });
  }

  const contentType = request.headers.get("content-type")?.split(";")[0].trim().toLowerCase();
  if (contentType !== "application/json") {
    return NextResponse.json({ error: "JSON content is required." }, { status: 415, headers: PRIVATE_HEADERS });
  }

  const contentLength = request.headers.get("content-length");
  if (contentLength && /^[0-9]+$/.test(contentLength) && Number(contentLength) > MAX_WORKSPACE_BYTES) {
    return NextResponse.json({ error: "Workspace is too large to save." }, { status: 413, headers: PRIVATE_HEADERS });
  }

  const parsedBody = await readBoundedJsonBody(request.body, MAX_WORKSPACE_BYTES);
  if (!parsedBody.ok) {
    return NextResponse.json(
      { error: parsedBody.reason === "too_large" ? "Workspace is too large to save." : "Invalid workspace payload." },
      { status: parsedBody.reason === "too_large" ? 413 : 400, headers: PRIVATE_HEADERS },
    );
  }
  const payload: unknown = parsedBody.value;

  if (
    typeof payload !== "object" ||
    payload === null ||
    !("workspace" in payload) ||
    !isWorkspaceData(payload.workspace)
  ) {
    return NextResponse.json({ error: "Workspace data failed validation." }, { status: 400, headers: PRIVATE_HEADERS });
  }

  const { supabase, userId } = await getAuthenticatedUserId();
  if (!userId) {
    return NextResponse.json({ error: "Authentication required." }, { status: 401, headers: PRIVATE_HEADERS });
  }

  const { error } = await supabase
    .from("student_workspace_data")
    .upsert(
      { user_id: userId, workspace_data: payload.workspace as unknown as Json },
      { onConflict: "user_id" },
    );

  if (error) {
    return NextResponse.json({ error: "Your workspace could not be saved. Check your access and try again." }, { status: 500, headers: PRIVATE_HEADERS });
  }

  return new NextResponse(null, { status: 204, headers: PRIVATE_HEADERS });
}
