#import "RhythmGameEngineBridge.h"
#import <OpenGLES/ES2/gl.h>

// Include C++ header - this file is .mm so it's compiled as Objective-C++
#include "RhythmGameEngine.h"

@implementation RhythmGameJudgementEvent
@end

@interface RhythmGameEngineBridge () {
    RhythmGameEngine* _engine;
}
@end

@implementation RhythmGameEngineBridge

- (instancetype)initWithWidth:(int)width height:(int)height {
    NSLog(@"🎮 [RhythmGameEngineBridge] initWithWidth:%d height:%d called", width, height);
    self = [super init];
    if (self) {
        NSLog(@"🎮 [RhythmGameEngineBridge] Creating C++ engine...");
        _engine = new RhythmGameEngine(width, height);
        NSLog(@"🎮 [RhythmGameEngineBridge] C++ engine created (not started yet - will start after countdown)");
        // Don't start the engine here - it will be started after the countdown
    }
    return self;
}

- (void)dealloc {
    if (_engine) {
        delete _engine;
        _engine = nullptr;
    }
}

- (void)resizeWithWidth:(int)width height:(int)height {
    if (_engine) {
        _engine->resize(width, height);
    }
}

- (void)setChartWithTimes:(NSArray<NSNumber *> *)times
                     lanes:(NSArray<NSNumber *> *)lanes
                     types:(NSArray<NSNumber *> *)types
                 durations:(NSArray<NSNumber *> *)durations
                directions:(NSArray<NSNumber *> *)directions {
    NSLog(@"🎮 [RhythmGameEngineBridge] setChartWithTimes called with %lu notes", (unsigned long)times.count);
    if (!_engine || times.count == 0) {
        NSLog(@"❌ [RhythmGameEngineBridge] ERROR: Engine is nil or no notes provided");
        return;
    }
    
    const NSUInteger count = times.count;
    if (lanes.count < count || types.count < count || durations.count < count || directions.count < count) {
        return;
    }
    
    ChartData chart;
    chart.notes.reserve(static_cast<size_t>(count));
    
    for (NSUInteger i = 0; i < count; ++i) {
        ChartNote note{};
        note.timeSeconds = times[i].doubleValue;
        note.lane = lanes[i].intValue;
        
        const int typeVal = types[i].intValue;
        if (typeVal == 1) {
            note.type = NoteType::Hold;
        } else if (typeVal == 2) {
            note.type = NoteType::Swipe;
        } else {
            note.type = NoteType::Tap;
        }
        
        note.durationSeconds = durations[i].doubleValue;
        note.swipeDirection = static_cast<::SwipeDirection>(directions[i].intValue);
        chart.notes.push_back(note);
    }
    
    _engine->setChart(chart);
    NSLog(@"🎮 [RhythmGameEngineBridge] Chart set successfully with %lu notes", (unsigned long)count);
}

- (void)setOptionsWithTravelTimeSeconds:(float)travelTimeSeconds {
    NSLog(@"🎮 [RhythmGameEngineBridge] setOptionsWithTravelTimeSeconds called with %f", travelTimeSeconds);
    if (_engine) {
        GameOptions options;
        options.travelTimeSeconds = travelTimeSeconds;
        _engine->setOptions(options);
        NSLog(@"🎮 [RhythmGameEngineBridge] Options set successfully");
    } else {
        NSLog(@"❌ [RhythmGameEngineBridge] ERROR: Engine is nil");
    }
}

- (void)start {
    NSLog(@"🎮 [RhythmGameEngineBridge] start() called");
    if (_engine) {
        _engine->start();
        NSLog(@"🎮 [RhythmGameEngineBridge] start() completed");
    } else {
        NSLog(@"❌ [RhythmGameEngineBridge] ERROR: Engine is nil");
    }
}

- (void)stop {
    if (_engine) {
        _engine->stop();
    }
}

- (void)restart {
    if (_engine) {
        _engine->start();
    }
}

- (void)updateWithAudioTimeSeconds:(double)audioTimeSeconds {
    if (_engine) {
        _engine->update(audioTimeSeconds);
    }
}

- (void)render {
    if (_engine) {
        _engine->render();
    }
}

- (void)onInputWithAction:(int)action
                pointerId:(int)pointerId
                        x:(float)x
                        y:(float)y
            timeSeconds:(double)timeSeconds {
    if (_engine) {
        _engine->onInput(action, pointerId, x, y, timeSeconds);
    }
}

- (NSArray<RhythmGameJudgementEvent *> *)pollEvents {
    if (!_engine) {
        return @[];
    }
    
    constexpr int kMaxEvents = 64;
    ::JudgementEvent cppEvents[kMaxEvents];
    const int count = _engine->pollEvents(cppEvents, kMaxEvents);
    
    if (count <= 0) {
        return @[];
    }
    
    NSMutableArray<RhythmGameJudgementEvent *> *result = [NSMutableArray arrayWithCapacity:count];
    for (int i = 0; i < count; ++i) {
        RhythmGameJudgementEvent *event = [[RhythmGameJudgementEvent alloc] init];
        const auto& cppEvent = cppEvents[i];
        
        // Convert C++ JudgementType to Objective-C enum
        switch (cppEvent.type) {
            case ::JudgementType::Perfect:
                event.type = RhythmGameJudgementTypePerfect;
                break;
            case ::JudgementType::Great:
                event.type = RhythmGameJudgementTypeGreat;
                break;
            case ::JudgementType::Good:
                event.type = RhythmGameJudgementTypeGood;
                break;
            case ::JudgementType::Okay:
                event.type = RhythmGameJudgementTypeOkay;
                break;
            case ::JudgementType::Miss:
                event.type = RhythmGameJudgementTypeMiss;
                break;
        }
        
        event.lane = cppEvent.lane;
        event.noteTimeSeconds = cppEvent.noteTimeSeconds;
        event.inputTimeSeconds = cppEvent.inputTimeSeconds;
        event.deltaSeconds = cppEvent.deltaSeconds;
        event.coverage = cppEvent.coverage;
        event.detectedDirection = static_cast<RhythmGameSwipeDirection>(static_cast<int>(cppEvent.detectedDirection));
        
        [result addObject:event];
    }
    
    return result;
}

- (float)getAverageAccuracy {
    if (_engine) {
        return _engine->getAverageAccuracy();
    }
    return 0.0f;
}

- (BOOL)isFinished {
    if (_engine) {
        return _engine->isFinished();
    }
    return NO;
}

@end

