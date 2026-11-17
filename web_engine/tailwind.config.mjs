/** @type {import('tailwindcss').Config} */
export default {
  content: ["./src/**/*.{astro,html,js,jsx,md,mdx,svelte,ts,tsx,vue}"],
  theme: {
    extend: {
      colors: {
        refero: {
          primary: "var(--refero-primary)",
          accent: "var(--refero-accent)",
          bg: "var(--refero-bg)",
          surface: "var(--refero-surface)",
          text: "var(--refero-text)",
          muted: "var(--refero-muted)",
          border: "var(--refero-border)",
        },
      },
      borderRadius: {
        refero: "var(--refero-radius)",
      },
      fontFamily: {
        heading: ["var(--refero-font-heading)", "system-ui", "sans-serif"],
        body: ["var(--refero-font-body)", "system-ui", "sans-serif"],
      },
    },
  },
  plugins: [],
};
