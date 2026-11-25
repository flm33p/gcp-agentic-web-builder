/** @type {import('tailwindcss').Config} */
export default {
  content: ["./src/**/*.{astro,html,js,jsx,md,mdx,svelte,ts,tsx,vue}"],
  safelist: [
    {
      pattern: /^(grid|flex|inline-flex|block|hidden)$/,
      variants: ["sm", "md", "lg"],
    },
    {
      pattern: /^grid-cols-[1-6]$/,
      variants: ["sm", "md", "lg"],
    },
    {
      pattern: /^col-span-[1-4]$/,
      variants: ["sm", "md", "lg"],
    },
    {
      pattern: /^(gap|space-y|space-x)-(1|2|3|4|5|6|8|10|12)$/,
      variants: ["sm", "md", "lg"],
    },
    {
      pattern: /^(p|px|py|pt|pb|pl|pr|m|mx|my|mt|mb)-(0|1|2|3|4|5|6|8|10|12|16)$/,
      variants: ["sm", "md", "lg"],
    },
    {
      pattern: /^text-(xs|sm|base|lg|xl|2xl|3xl|4xl|5xl)$/,
      variants: ["sm", "md", "lg"],
    },
    {
      pattern: /^font-(normal|medium|semibold|bold|extrabold)$/,
    },
    {
      pattern: /^(items|justify)-(start|center|end|between|stretch)$/,
      variants: ["sm", "md", "lg"],
    },
    {
      pattern: /^max-w-(xl|2xl|3xl|4xl|5xl|6xl|full)$/,
    },
    {
      pattern: /^rounded-(none|sm|md|lg|xl|2xl|full)$/,
    },
    {
      pattern: /^shadow-(sm|md|lg|xl)$/,
    },
  ],
  theme: {
    extend: {
      colors: {
        refero: {
          primary: "var(--refero-primary)",
          primaryText: "var(--refero-primary-text)",
          accent: "var(--refero-accent)",
          bg: "var(--refero-bg)",
          surface: "var(--refero-surface)",
          text: "var(--refero-text)",
          muted: "var(--refero-muted)",
          border: "var(--refero-border)",
          activeBg: "var(--refero-active-bg)",
          activeText: "var(--refero-active-text)",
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
