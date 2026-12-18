import { useEffect, useState } from 'react';
import { StyleSheet } from 'react-native';
import Animated from 'react-native-reanimated';

const pulse = {
  from: { opacity: 0.3 },
  to: { opacity: 1 },
};

/** One view with a Reanimated CSS transition (runs once after mount) and a CSS animation (runs once). */
export function CssBox() {
  const [wide, setWide] = useState(false);

  useEffect(() => {
    const timer = setTimeout(() => setWide(true), 300);
    return () => clearTimeout(timer);
  }, []);

  return (
    <Animated.View
      style={[
        styles.box,
        {
          width: wide ? 200 : 80,
          transitionProperty: 'width',
          transitionDuration: 500,
          animationName: pulse,
          animationDuration: 800,
        },
      ]}
    />
  );
}

const styles = StyleSheet.create({
  box: { height: 40, borderRadius: 8, backgroundColor: '#3b6' },
});
