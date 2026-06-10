#pragma once

#include <OpenGLES/ES2/gl.h>
#include <array>
#include <vector>
#include <map>

enum class NoteType {
    Tap,
    Hold,
    Swipe,
};

enum class SwipeDirection {
    None,
    Up,
    Down,
    Left,
    Right
};

struct ChartNote {
    double timeSeconds = 0.0;
    int lane = 0;
    double durationSeconds = 0.0;
    NoteType type = NoteType::Tap;
    SwipeDirection swipeDirection = SwipeDirection::None;
};

struct ChartData {
    std::vector<ChartNote> notes;
};

struct GameOptions {
    float travelTimeSeconds = 2.2f;
};

struct NoteState {
    bool hit = false;
    bool missed = false;
    bool isHolding = false;
    double fadeStartSeconds = 0.0;
    double missTimeSeconds = 0.0;
    double holdStartSeconds = 0.0;
    double holdReleaseTargetSeconds = 0.0;
    float holdStartCoverage = 0.0f;
    int holdingPointerId = -1;
};

struct LaneVisualState {
    float hitTimer = 0.0f;
    float missTimer = 0.0f;
};

struct Color {
    float r = 1.0f;
    float g = 1.0f;
    float b = 1.0f;
    float a = 1.0f;
};

struct Vertex {
    float x;
    float y;
    float r;
    float g;
    float b;
    float a;
};

enum class JudgementType {
    Perfect,
    Great,
    Good,
    Okay,
    Miss
};

struct JudgementEvent {
    JudgementType type;
    int lane;
    double noteTimeSeconds;
    double inputTimeSeconds;
    double deltaSeconds;
    float coverage;
    SwipeDirection detectedDirection = SwipeDirection::None;
};

struct TouchState {
    float startX;
    float startY;
    double startTime;
    bool processed; // If true, this touch has already triggered a hit (e.g. Tap)
    int lane = -1;
    int holdNoteIndex = -1;
    bool holdActive = false;
};

class RhythmGameEngine {
public:
    static constexpr int kLaneCount = 4;

    RhythmGameEngine(int width, int height);
    ~RhythmGameEngine();

    void resize(int width, int height);

    void setChart(const ChartData& chart);
    void setOptions(const GameOptions& options);

    void start();
    void stop();

    void update(double audioTimeSeconds);
    void render();

    // Replaces onTouch with more detailed input handling
    // action: 0=DOWN, 1=UP, 2=MOVE (matching Android constants roughly, or custom)
    void onInput(int action, int pointerId, float x, float y, double timeSeconds);
    
    int pollEvents(JudgementEvent* out, int maxEvents);
    float getAverageAccuracy() const;
    bool isFinished() const;

private:
    void initializeChart();
    void initializeGlResources();
    void releaseGlResources();
    void buildBackground();
    void updateLaneMetrics();
    void drawBackground() const;
    void drawLanes();
    void drawLanePads();
    void drawHitLine();
    void drawHitCircles();
    void drawNotes();
    void drawVertices(const std::vector<Vertex>& vertices, GLenum mode) const;
    void rebuildLaneLookups();
    void advanceLaneCursor(int lane);
    
    // Input helpers
    int handleTap(int lane, double timeSeconds, float x, float y, int pointerId);
    void handleSwipe(int lane, double timeSeconds, float startX, float startY, float endX, float endY);
    void handleHoldRelease(int noteIndex, int pointerId, double timeSeconds);
    int pickLaneFromX(float normalizedX) const;
    float timeToY(double noteTime) const;
    float overlapRatio(float distance) const;
    void highlightLane(int lane, bool hit);
    void processMisses();
    void enqueueJudgement(JudgementType type, int lane, double noteTime, double inputTime, double delta, float coverage, SwipeDirection detectedDirection = SwipeDirection::None);

    static void addGradientQuad(std::vector<Vertex>& buffer, float left, float top, float right, float bottom, const Color& topColor, const Color& bottomColor);
    static void addSolidQuad(std::vector<Vertex>& buffer, float left, float top, float right, float bottom, const Color& color);
    static void addCircle(std::vector<Vertex>& buffer, float centerX, float centerY, float radius, const Color& color, int segments = 32);
    static void addArrow(std::vector<Vertex>& buffer, float centerX, float centerY, float size, SwipeDirection dir, const Color& color);

    int width_ = 0;
    int height_ = 0;
    bool running_ = false;
    ChartData chart_;
    GameOptions options_;
    
    // State
    double currentAudioTimeSeconds_ = 0.0;
    double lastUpdateSeconds_ = 0.0;
    bool hasUpdatedOnce_ = false;
    int score_ = 0;
    int combo_ = 0;
    int maxCombo_ = 0;
    float totalAccuracy_ = 0.0f;
    int noteCount_ = 0;
    
    std::vector<NoteState> noteStates_;
    std::array<LaneVisualState, kLaneCount> laneVisuals_;
    std::vector<JudgementEvent> pendingEvents_;
    std::array<std::vector<size_t>, kLaneCount> laneNoteIndices_;
    std::array<size_t, kLaneCount> laneNextCursor_;
    std::map<int, TouchState> activeTouches_;
    std::array<int, kLaneCount> laneTouchCounts_{};

    // Graphics
    GLuint program_ = 0;
    GLuint vertexBuffer_ = 0;
    GLint positionHandle_ = -1;
    GLint colorHandle_ = -1;
    GLint aspectRatioHandle_ = -1;

    std::vector<Vertex> backgroundVertices_;
    std::vector<Vertex> tempVertices_;

    // Layout metrics
    float laneWidth_ = 0.0f;
    float circleRadius_ = 0.0f;
    float hitCircleCenterY_ = 0.0f;
    std::vector<std::pair<float, float>> laneBounds_;
    std::vector<float> laneCenters_;

    // Constants/Settings
    const float laneAreaWidth_ = 1.8f; // Total width of lanes in normalized coords (unscaled)
    const float laneSpacing_ = 0.02f;
    const float hitLineY_ = -0.6f;
    const float spawnY_ = 1.2f;
    const float lanePadHeight_ = 0.3f;
    const Color backgroundTop_{0.1f, 0.1f, 0.2f, 1.0f};
    const Color backgroundBottom_{0.05f, 0.05f, 0.1f, 1.0f};
    const Color laneBaseColor_{0.2f, 0.2f, 0.25f, 0.6f}; // Visible lane background
    const Color laneHighlightColor_{1.0f, 1.0f, 1.0f, 0.6f}; // Match hit circle highlight color (white)
    const Color laneMissColor_{0.8f, 0.2f, 0.2f, 0.8f};
    const Color laneHoldColor_{1.0f, 1.0f, 1.0f, 0.5f}; // White for hold, matching hit circles
    const Color laneBorderColor_{0.4f, 0.4f, 0.5f, 0.8f}; // Border color for lane dividers - more visible
    const Color hitLineColor_{1.0f, 1.0f, 1.0f, 0.8f};
    const Color noteBodyColor_{0.4f, 0.8f, 1.0f, 1.0f};
    const Color noteOutlineColor_{1.0f, 1.0f, 1.0f, 1.0f};
    const Color hitCircleBase_{1.0f, 1.0f, 1.0f, 0.2f};
    const Color hitCircleHighlight_{1.0f, 1.0f, 1.0f, 0.6f};

    // Judgement Windows (seconds)
    const double missWindow_ = 0.200;
    
    // Coverage Thresholds (overlap ratio 0.0 to 1.0)
    const float minimumTapCoverage_ = 0.2f;
    const float okayCoverageMin_ = 0.3f;
    const float goodCoverageMin_ = 0.5f;
    const float greatCoverageMin_ = 0.7f;
    const float perfectCoverageMin_ = 0.85f;

    // Swipe constants
    const float minSwipeDistance_ = 0.05f; // Normalized coordinates

    float travelTimeSeconds_ = 2.2f;
};
