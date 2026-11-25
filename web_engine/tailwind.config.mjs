/** @type {import('tailwindcss').Config} */
export default {
  content: ["./src/**/*.{astro,html,js,jsx,md,mdx,svelte,ts,tsx,vue}"],
  theme: {
    extend: {
      colors: {
        awb: {
          primary: "var(--awb-primary)",
          accent: "var(--awb-accent)",
          bg: "var(--awb-bg)",
          surface: "var(--awb-surface)",
          text: "var(--awb-text)",
          muted: "var(--awb-muted)",
          border: "var(--awb-border)",
          activeBg: "var(--awb-active-bg)",
          activeText: "var(--awb-active-text)",
        },
      },
      borderRadius: {
        awb: "var(--awb-radius)",
      },
      fontFamily: {
        heading: ["var(--awb-font-heading)", "system-ui", "sans-serif"],
        body: ["var(--awb-font-body)", "system-ui", "sans-serif"],
      },
    },
  },
  plugins: [],
};
