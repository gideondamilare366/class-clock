import { redirect } from "next/navigation";

/**
 * The Student sign-in screen is temporarily hidden from the public preview.
 * Authentication components and server-side access controls remain intact.
 */
export default function LoginPage() {
  redirect("/");
}
