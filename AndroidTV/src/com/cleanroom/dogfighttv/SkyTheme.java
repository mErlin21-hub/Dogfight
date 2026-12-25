package com.cleanroom.dogfighttv;

/** Exact 26-band copper sky themes matching SkyThemes.swift. */
public enum SkyTheme {
    CLASSIC_COBALT("CLASSIC COBALT",
        new int[] {
            0xFF000000, 0xFF000010, 0xFF000020, 0xFF000030, 0xFF000041, 0xFF000051,
            0xFF000062, 0xFF000072, 0xFF000082, 0xFF000093, 0xFF0000A3, 0xFF0000B3,
            0xFF0000C4, 0xFF0000D4, 0xFF0000E4, 0xFF0000F5, 0xFF0311F5, 0xFF0921F5,
            0xFF1232F5, 0xFF1A43F5, 0xFF2254F6, 0xFF2A64F6, 0xFF3375F6, 0xFF3B86F7,
            0xFF4397F7, 0xFF4CA7F8
        },
        64, 230, 0xFF247029, 0xFF75FA4C, 0xFF47D129, 0xFFEBF0F5, 1.0, false, false, false),

    SUNSET_ACE("SUNSET ACE",
        new int[] {
            0xFF12061E, 0xFF1C0828, 0xFF280B30, 0xFF360F36, 0xFF46133A, 0xFF58173D,
            0xFF6C1B3D, 0xFF801F3B, 0xFF942437, 0xFFA82B31, 0xFFBA342B, 0xFFCA3F25,
            0xFFD84B20, 0xFFE2591D, 0xFFEA681B, 0xFFF0781B, 0xFFF4881E, 0xFFF79725,
            0xFFF9A62F, 0xFFFAB53C, 0xFFFBC34C, 0xFFFCD05D, 0xFFFDDC70, 0xFFFEE684,
            0xFFFEEF9A, 0xFFFFF5B2
        },
        48, 166, 0xFF2E1A1F, 0xFF617A2E, 0xFFB88F38, 0xFFFFDBB8, 1.0, false, false, false),

    STORM_FRONT("STORM FRONT",
        new int[] {
            0xFF0B0E14, 0xFF0E121A, 0xFF121720, 0xFF161C27, 0xFF1A212E, 0xFF1E2635,
            0xFF222C3C, 0xFF273243, 0xFF2B384A, 0xFF303E51, 0xFF354458, 0xFF3A4A5F,
            0xFF3F5166, 0xFF45586D, 0xFF4A5E74, 0xFF50657B, 0xFF566C82, 0xFF5C7389,
            0xFF637A90, 0xFF6A8197, 0xFF71899E, 0xFF7890A4, 0xFF8098AB, 0xFF88A0B2,
            0xFF90A8B9, 0xFF98B0C0
        },
        24, 90, 0xFF1F332B, 0xFF3D753D, 0xFF619961, 0xFF808FA3, 1.7, true, false, false),

    NIGHT_PATROL("NIGHT PATROL",
        new int[] {
            0xFF020308, 0xFF03050C, 0xFF040710, 0xFF050915, 0xFF060B1A, 0xFF070E20,
            0xFF081026, 0xFF0A132C, 0xFF0B1633, 0xFF0D193A, 0xFF0F1C41, 0xFF112048,
            0xFF132450, 0xFF152857, 0xFF172C5E, 0xFF1A3065, 0xFF1C356C, 0xFF1F3A73,
            0xFF223F7A, 0xFF254480, 0xFF284987, 0xFF2B4E8D, 0xFF2F5494, 0xFF335A9A,
            0xFF3760A0, 0xFF3B66A6
        },
        96, 250, 0xFF0D241A, 0xFF1A4224, 0xFF388547, 0xFF8FA3C7, 1.0, false, true, true);

    public final String label;
    public final int[] skyBands;
    public final int starCount;
    public final int starAlpha;
    public final int hillColor;
    public final int groundColor;
    public final int groundEdgeColor;
    public final int cloudColor;
    public final double cloudSpeedMult;
    public final boolean supportsLightning;
    public final boolean litHangars;
    public final boolean brightTracers;

    SkyTheme(String label, int[] skyBands, int starCount, int starAlpha, int hillColor,
             int groundColor, int groundEdgeColor, int cloudColor, double cloudSpeedMult,
             boolean supportsLightning, boolean litHangars, boolean brightTracers) {
        this.label = label; this.skyBands = skyBands; this.starCount = starCount;
        this.starAlpha = starAlpha; this.hillColor = hillColor;
        this.groundColor = groundColor; this.groundEdgeColor = groundEdgeColor;
        this.cloudColor = cloudColor; this.cloudSpeedMult = cloudSpeedMult;
        this.supportsLightning = supportsLightning;
        this.litHangars = litHangars; this.brightTracers = brightTracers;
    }

    public SkyTheme next() {
        SkyTheme[] all = values();
        return all[(ordinal() + 1) % all.length];
    }
}
