export default {
    content: ["./index.html", "./src/**/*.{ts,tsx}"],
    theme: {
        extend: {
            colors: {
                ink: "#091412",
                shell: "#0d1a18",
                panel: "#122321",
                panelSoft: "#172c29",
                stroke: "#24413d",
                accent: "#45d0c2",
                accentSoft: "#173c39",
                success: "#21c47b",
                warning: "#f7a928",
                danger: "#f05f57",
            },
            boxShadow: {
                panel: "0 14px 40px rgba(3, 9, 8, 0.28)",
            },
        },
    },
    plugins: [],
};
