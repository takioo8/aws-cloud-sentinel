/* ============================================================
   AWS Cloud Sentinel — Main JavaScript
   Vanilla ES6+, IIFE-wrapped, no global pollution
   ============================================================ */

(function () {
  'use strict';

  /** @type {boolean} Whether the user prefers reduced motion */
  const prefersReducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  // ==========================================================
  // 1. MOBILE NAVIGATION
  // ==========================================================

  /**
   * Initializes the mobile hamburger menu toggle with focus trapping,
   * Escape key close, and aria-expanded updates.
   */
  const initMobileNav = () => {
    const toggle = document.querySelector('.mobile-menu-toggle');
    const navLinks = document.querySelector('.nav-links');
    const body = document.body;

    if (!toggle || !navLinks) return;

    /** Close the mobile nav overlay */
    const closeNav = () => {
      body.classList.remove('nav-open');
      toggle.setAttribute('aria-expanded', 'false');
      toggle.focus();
    };

    /** Open the mobile nav overlay */
    const openNav = () => {
      body.classList.add('nav-open');
      toggle.setAttribute('aria-expanded', 'true');
      // Focus the first nav link after opening
      const firstLink = navLinks.querySelector('a');
      if (firstLink) firstLink.focus();
    };

    // Toggle on hamburger click
    toggle.addEventListener('click', () => {
      const isOpen = body.classList.contains('nav-open');
      if (isOpen) {
        closeNav();
      } else {
        openNav();
      }
    });

    // Close on nav link click
    navLinks.querySelectorAll('a').forEach((link) => {
      link.addEventListener('click', () => {
        if (body.classList.contains('nav-open')) {
          closeNav();
        }
      });
    });

    // Close on Escape key
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape' && body.classList.contains('nav-open')) {
        closeNav();
      }
    });

    // Focus trap within open mobile menu
    navLinks.addEventListener('keydown', (e) => {
      if (e.key !== 'Tab' || !body.classList.contains('nav-open')) return;

      const focusable = navLinks.querySelectorAll('a, button');
      const first = focusable[0];
      const last = focusable[focusable.length - 1];

      if (e.shiftKey && document.activeElement === first) {
        e.preventDefault();
        last.focus();
      } else if (!e.shiftKey && document.activeElement === last) {
        e.preventDefault();
        first.focus();
      }
    });
  };

  // ==========================================================
  // 2. SCROLL-BASED SECTION REVEAL (with staggered children)
  // ==========================================================

  /**
   * Uses Intersection Observer to add `.visible` class to sections
   * and their `.reveal-item` children, triggering CSS fade-in-up
   * animations with staggered cascade delays.
   */
  const initScrollReveal = () => {
    if (prefersReducedMotion) {
      // If reduced motion preferred, make all sections & items visible immediately
      document.querySelectorAll('.section').forEach((section) => {
        section.classList.add('visible');
      });
      document.querySelectorAll('.reveal-item').forEach((item) => {
        item.classList.add('revealed');
      });
      return;
    }

    const sections = document.querySelectorAll('.section');
    if (!sections.length) return;

    const sectionObserver = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            entry.target.classList.add('visible');

            // Stagger reveal of child items within this section
            const items = entry.target.querySelectorAll('.reveal-item');
            items.forEach((item) => {
              // Use the CSS custom property --reveal-delay for stagger timing
              const delay = getComputedStyle(item).getPropertyValue('--reveal-delay').trim();
              const delayMs = delay ? parseFloat(delay) : 0;
              setTimeout(() => {
                item.style.opacity = '1';
                item.style.transform = 'translateY(0)';
              }, delayMs);
            });

            sectionObserver.unobserve(entry.target); // Only animate once
          }
        });
      },
      {
        rootMargin: '100px 0px',
        threshold: 0.15,
      }
    );

    sections.forEach((section) => sectionObserver.observe(section));
  };

  // ==========================================================
  // 3. CHART.JS VISUALIZATIONS
  // ==========================================================

  /**
   * Initializes all three Chart.js charts if Chart is available
   * and the canvas elements exist in the DOM.
   */
  const initCharts = () => {
    if (typeof Chart === 'undefined') return;

    // Common chart defaults for dark theme
    Chart.defaults.color = '#94a3b8';
    Chart.defaults.font.family = "'Inter', system-ui, sans-serif";
    Chart.defaults.font.size = 13;

    /** Chart 1: Alert Severity Doughnut */
    const initAlertSeverity = () => {
      const canvas = document.getElementById('chartAlertSeverity');
      if (!canvas) return;

      const ctx = canvas.getContext('2d');

      // Center text plugin for doughnut
      const centerTextPlugin = {
        id: 'centerText',
        afterDraw: (chart) => {
          const { width, height } = chart;
          const ctx = chart.ctx;
          ctx.save();

          const total = chart.data.datasets[0].data.reduce((a, b) => a + b, 0);
          ctx.font = `bold ${Math.max(16, height * 0.08)}px 'Inter', sans-serif`;
          ctx.fillStyle = '#f1f5f9';
          ctx.textAlign = 'center';
          ctx.textBaseline = 'middle';
          ctx.fillText(`${total}`, width / 2, height / 2 - 8);

          ctx.font = `${Math.max(11, height * 0.04)}px 'Inter', sans-serif`;
          ctx.fillStyle = '#94a3b8';
          ctx.fillText('Total Alerts', width / 2, height / 2 + 14);

          ctx.restore();
        },
      };

      try {
        new Chart(ctx, {
          type: 'doughnut',
          data: {
            labels: ['Critical', 'Warning', 'Info'],
            datasets: [
              {
                data: [35, 50, 15],
                backgroundColor: ['#ef4444', '#f59e0b', '#3b82f6'],
                borderColor: ['#ef4444', '#f59e0b', '#3b82f6'],
                borderWidth: 1,
                hoverOffset: 8,
              },
            ],
          },
          options: {
            responsive: true,
            maintainAspectRatio: true,
            cutout: '65%',
            animation: {
              animateRotate: true,
              animateScale: true,
              duration: prefersReducedMotion ? 0 : 800,
              easing: 'easeOutCubic',
            },
            plugins: {
              legend: {
                position: 'bottom',
                labels: {
                  padding: 16,
                  usePointStyle: true,
                  pointStyleWidth: 12,
                  font: { size: 13, weight: '500' },
                },
              },
              tooltip: {
                backgroundColor: '#1e293b',
                titleColor: '#f1f5f9',
                bodyColor: '#94a3b8',
                borderColor: '#334155',
                borderWidth: 1,
                padding: 12,
                cornerRadius: 8,
                callbacks: {
                  label: (context) => {
                    const total = context.dataset.data.reduce((a, b) => a + b, 0);
                    const pct = ((context.parsed / total) * 100).toFixed(0);
                    return ` ${context.label}: ${context.parsed} (${pct}%)`;
                  },
                },
              },
            },
          },
          plugins: [centerTextPlugin],
        });
      } catch (err) {
        console.error('Failed to create Alert Severity chart:', err);
      }
    };

    /** Chart 2: Alert Categories Horizontal Bar */
    const initAlertCategories = () => {
      const canvas = document.getElementById('chartAlertCategories');
      if (!canvas) return;

      const ctx = canvas.getContext('2d');

      try {
        new Chart(ctx, {
          type: 'bar',
          data: {
            labels: ['Resource', 'Network', 'Availability', 'Database', 'Monitoring'],
            datasets: [
              {
                data: [40, 25, 20, 30, 15],
                backgroundColor: [
                  '#3b82f6',
                  '#8b5cf6',
                  '#ef4444',
                  '#06b6d4',
                  '#f59e0b',
                ],
                borderColor: [
                  '#3b82f6',
                  '#8b5cf6',
                  '#ef4444',
                  '#06b6d4',
                  '#f59e0b',
                ],
                borderWidth: 1,
                borderRadius: 4,
                barThickness: 24,
              },
            ],
          },
          options: {
            indexAxis: 'y',
            responsive: true,
            maintainAspectRatio: true,
            animation: {
              duration: prefersReducedMotion ? 0 : 800,
              easing: 'easeOutCubic',
              delay: (context) => {
                // Progressive bar rendering — each bar animates after the previous
                const delay = context.dataIndex * 100;
                return context.mode === 'default' ? delay : 0;
              },
            },
            scales: {
              x: {
                beginAtZero: true,
                grid: {
                  color: 'rgba(51, 65, 85, 0.4)',
                  drawBorder: false,
                },
                ticks: {
                  font: { size: 12 },
                },
              },
              y: {
                grid: {
                  display: false,
                },
                ticks: {
                  font: { size: 13, weight: '500' },
                },
              },
            },
            plugins: {
              legend: {
                display: false,
              },
              tooltip: {
                backgroundColor: '#1e293b',
                titleColor: '#f1f5f9',
                bodyColor: '#94a3b8',
                borderColor: '#334155',
                borderWidth: 1,
                padding: 12,
                cornerRadius: 8,
              },
              // Data labels at end of bars
              datalabels: {
                display: false, // We'll use a custom plugin instead
              },
            },
          },
          plugins: [
            {
              id: 'barEndLabels',
              afterDatasetsDraw: (chart) => {
                const ctx = chart.ctx;
                chart.data.datasets[0].data.forEach((value, index) => {
                  const meta = chart.getDatasetMeta(0);
                  const bar = meta.data[index];
                  ctx.save();
                  ctx.font = "bold 12px 'Inter', sans-serif";
                  ctx.fillStyle = '#f1f5f9';
                  ctx.textAlign = 'left';
                  ctx.textBaseline = 'middle';
                  ctx.fillText(value, bar.x + 6, bar.y);
                  ctx.restore();
                });
              },
            },
          ],
        });
      } catch (err) {
        console.error('Failed to create Alert Categories chart:', err);
      }
    };

    /** Chart 3: Metric Throughput Line */
    const initMetricThroughput = () => {
      const canvas = document.getElementById('chartMetricThroughput');
      if (!canvas) return;

      const ctx = canvas.getContext('2d');

      // Simulated hourly data (24 points)
      const hours = Array.from({ length: 24 }, (_, i) => `${i}:00`);
      const values = [
        980, 960, 950, 955, 970, 990, 1020, 1050,
        1080, 1100, 1095, 1080, 1060, 1050, 1070, 1090,
        1100, 1085, 1060, 1040, 1020, 1000, 985, 975,
      ];

      try {
        // Create gradient fill
        const gradient = ctx.createLinearGradient(0, 0, 0, 300);
        gradient.addColorStop(0, 'rgba(59, 130, 246, 0.25)');
        gradient.addColorStop(1, 'rgba(59, 130, 246, 0.02)');

        new Chart(ctx, {
          type: 'line',
          data: {
            labels: hours,
            datasets: [
              {
                label: 'Metrics/sec',
                data: values,
                fill: true,
                backgroundColor: gradient,
                borderColor: '#3b82f6',
                borderWidth: 2,
                pointRadius: 2,
                pointHoverRadius: 5,
                pointBackgroundColor: '#3b82f6',
                pointHoverBackgroundColor: '#fff',
                pointBorderColor: '#3b82f6',
                pointHoverBorderColor: '#3b82f6',
                tension: 0.3,
              },
            ],
          },
          options: {
            responsive: true,
            maintainAspectRatio: true,
            animation: {
              duration: prefersReducedMotion ? 0 : 800,
              easing: 'easeOutCubic',
            },
            scales: {
              x: {
                grid: {
                  color: 'rgba(51, 65, 85, 0.3)',
                  drawBorder: false,
                },
                ticks: {
                  font: { size: 11 },
                  maxRotation: 0,
                  autoSkip: true,
                  maxTicksLimit: 8,
                },
              },
              y: {
                min: 800,
                max: 1200,
                grid: {
                  color: 'rgba(51, 65, 85, 0.3)',
                  drawBorder: false,
                },
                ticks: {
                  font: { size: 12 },
                  stepSize: 100,
                },
              },
            },
            plugins: {
              legend: {
                display: false,
              },
              tooltip: {
                backgroundColor: '#1e293b',
                titleColor: '#f1f5f9',
                bodyColor: '#94a3b8',
                borderColor: '#334155',
                borderWidth: 1,
                padding: 12,
                cornerRadius: 8,
                intersect: false,
                mode: 'index',
              },
            },
            interaction: {
              intersect: false,
              mode: 'nearest',
            },
          },
        });
      } catch (err) {
        console.error('Failed to create Metric Throughput chart:', err);
      }
    };

    // Initialize all charts
    initAlertSeverity();
    initAlertCategories();
    initMetricThroughput();
  };

  // ==========================================================
  // 4. QUOTE CAROUSEL
  // ==========================================================

  /**
   * Initializes the quote carousel with auto-advance, prev/next buttons,
   * dot indicators, infinite wrap, and accessibility support.
   */
  const initCarousel = () => {
    const carousel = document.querySelector('.carousel');
    const track = document.getElementById('carouselTrack');
    const dotsContainer = document.querySelector('.carousel-dots');
    const prevBtn = document.querySelector('.carousel-btn--prev');
    const nextBtn = document.querySelector('.carousel-btn--next');

    if (!carousel || !track) return;

    const slides = track.querySelectorAll('.carousel-slide');
    const totalSlides = slides.length;

    if (totalSlides === 0) return;

    let currentIndex = 0;
    let autoAdvanceTimer = null;
    let isPaused = false;

    // Create aria-live region for screen reader announcements
    const liveRegion = document.createElement('div');
    liveRegion.setAttribute('aria-live', 'polite');
    liveRegion.setAttribute('aria-atomic', 'true');
    liveRegion.className = 'sr-only';
    carousel.appendChild(liveRegion);

    /** Announce slide change to screen readers */
    const announceSlide = (index) => {
      const slide = slides[index];
      if (!slide) return;
      const label = slide.getAttribute('aria-label') || `Slide ${index + 1} of ${totalSlides}`;
      liveRegion.textContent = label;
    };

    /** Move the carousel to a given slide index */
    const goToSlide = (index) => {
      currentIndex = ((index % totalSlides) + totalSlides) % totalSlides; // Wrap around
      track.style.transform = `translateX(-${currentIndex * 100}%)`;

      // Update dot indicators
      dotsContainer.querySelectorAll('.carousel-dot').forEach((dot, i) => {
        dot.classList.toggle('active', i === currentIndex);
        dot.setAttribute('aria-selected', i === currentIndex ? 'true' : 'false');
      });

      // Update slide aria attributes
      slides.forEach((slide, i) => {
        slide.setAttribute('aria-hidden', i !== currentIndex ? 'true' : 'false');
      });

      announceSlide(currentIndex);
    };

    // Create dot indicators
    if (dotsContainer) {
      for (let i = 0; i < totalSlides; i++) {
        const dot = document.createElement('button');
        dot.className = `carousel-dot${i === 0 ? ' active' : ''}`;
        dot.setAttribute('role', 'tab');
        dot.setAttribute('aria-label', `Go to slide ${i + 1}`);
        dot.setAttribute('aria-selected', i === 0 ? 'true' : 'false');
        dot.addEventListener('click', () => {
          goToSlide(i);
          resetAutoAdvance();
        });
        dotsContainer.appendChild(dot);
      }
    }

    // Previous button
    if (prevBtn) {
      prevBtn.addEventListener('click', () => {
        goToSlide(currentIndex - 1);
        resetAutoAdvance();
      });
    }

    // Next button
    if (nextBtn) {
      nextBtn.addEventListener('click', () => {
        goToSlide(currentIndex + 1);
        resetAutoAdvance();
      });
    }

    /** Start auto-advance timer (6-second interval) */
    const startAutoAdvance = () => {
      if (prefersReducedMotion) return; // No auto-advance if reduced motion
      if (autoAdvanceTimer) clearInterval(autoAdvanceTimer);
      autoAdvanceTimer = setInterval(() => {
        if (!isPaused) {
          goToSlide(currentIndex + 1);
        }
      }, 6000);
    };

    /** Reset and restart auto-advance after user interaction */
    const resetAutoAdvance = () => {
      clearInterval(autoAdvanceTimer);
      startAutoAdvance();
    };

    // Pause on hover
    carousel.addEventListener('mouseenter', () => { isPaused = true; });
    carousel.addEventListener('mouseleave', () => { isPaused = false; });

    // Pause on focus within carousel
    carousel.addEventListener('focusin', () => { isPaused = true; });
    carousel.addEventListener('focusout', () => { isPaused = false; });

    // Initialize first slide state
    goToSlide(0);
    startAutoAdvance();
  };

  // ==========================================================
  // 5. COPY CODE BUTTON
  // ==========================================================

  /**
   * Initializes the copy-to-clipboard button in the CTA section.
   * Uses the Clipboard API with a fallback for older browsers.
   */
  const initCopyButton = () => {
    const copyBtn = document.querySelector('.copy-btn');
    const codeBlock = document.querySelector('.cta-code-snippet code');

    if (!copyBtn || !codeBlock) return;

    /** Show "Copied!" feedback for 2 seconds */
    const showCopiedFeedback = () => {
      const originalText = copyBtn.querySelector('span');
      if (!originalText) return;

      originalText.textContent = 'Copied!';
      copyBtn.classList.add('copied');

      setTimeout(() => {
        originalText.textContent = 'Copy';
        copyBtn.classList.remove('copied');
      }, 2000);
    };

    copyBtn.addEventListener('click', () => {
      const text = codeBlock.textContent || codeBlock.innerText;

      // Clipboard API (modern browsers)
      if (navigator.clipboard && navigator.clipboard.writeText) {
        try {
          navigator.clipboard.writeText(text).then(showCopiedFeedback).catch(() => {
            fallbackCopy(text);
          });
        } catch (err) {
          fallbackCopy(text);
        }
      } else {
        fallbackCopy(text);
      }
    });

    /** Fallback copy using execCommand */
    const fallbackCopy = (text) => {
      try {
        const textarea = document.createElement('textarea');
        textarea.value = text;
        textarea.style.position = 'fixed';
        textarea.style.opacity = '0';
        document.body.appendChild(textarea);
        textarea.select();
        document.execCommand('copy');
        document.body.removeChild(textarea);
        showCopiedFeedback();
      } catch (err) {
        console.error('Failed to copy text:', err);
      }
    };
  };

  // ==========================================================
  // 6. SMOOTH SCROLL
  // ==========================================================

  /**
   * Enables smooth scrolling for all anchor links with an offset
   * for the sticky header height (70px).
   */
  const initSmoothScroll = () => {
    const headerHeight = 70; // matches --header-height

    document.querySelectorAll('a[href^="#"]').forEach((anchor) => {
      anchor.addEventListener('click', (e) => {
        const targetId = anchor.getAttribute('href');
        if (!targetId || targetId === '#') return;

        const target = document.querySelector(targetId);
        if (!target) return;

        e.preventDefault();

        const targetPosition = target.getBoundingClientRect().top + window.pageYOffset - headerHeight;

        if (prefersReducedMotion) {
          window.scrollTo(0, targetPosition);
        } else {
          window.scrollTo({
            top: targetPosition,
            behavior: 'smooth',
          });
        }
      });
    });
  };

  // ==========================================================
  // 7. ACTIVE NAV HIGHLIGHT
  // ==========================================================

  /**
   * Uses Intersection Observer on major sections to highlight
   * the corresponding navigation link with an `.active` class.
   */
  const initActiveNavHighlight = () => {
    const navLinks = document.querySelectorAll('.nav-links a[href^="#"]');
    const sections = document.querySelectorAll('section[id]');

    if (!navLinks.length || !sections.length) return;

    /** Map of section IDs to their corresponding nav links */
    const sectionNavMap = new Map();
    navLinks.forEach((link) => {
      const href = link.getAttribute('href');
      if (href && href.startsWith('#')) {
        sectionNavMap.set(href.substring(1), link);
      }
    });

    let currentActiveLink = null;

    /** Remove active class from all nav links and add to the given one */
    const setActiveLink = (link) => {
      if (currentActiveLink) {
        currentActiveLink.classList.remove('active');
      }
      if (link) {
        link.classList.add('active');
      }
      currentActiveLink = link;
    };

    const observer = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            const id = entry.target.id;
            const link = sectionNavMap.get(id);
            if (link) {
              setActiveLink(link);
            }
          }
        });
      },
      {
        rootMargin: `-70px 0px -50% 0px`,
        threshold: 0,
      }
    );

    sections.forEach((section) => observer.observe(section));
  };

  // ==========================================================
  // 8. LOADING SPINNER / PROGRESS BAR
  // ==========================================================

  /**
   * Manages the page loading spinner and progress bar.
   * Progress bar animates from 0% to 100% during page load,
   * then both spinner and bar fade out.
   */
  const initLoader = () => {
    const loader = document.querySelector('.page-loader');
    const bar = document.querySelector('.loader-bar');

    if (!loader && !bar) return;

    // Animate progress bar
    if (bar) {
      const stages = [20, 50, 75, 90, 100];
      let currentStage = 0;

      const advanceBar = () => {
        if (currentStage < stages.length) {
          bar.style.width = `${stages[currentStage]}%`;
          currentStage++;
          const delay = currentStage < stages.length ? 200 + Math.random() * 300 : 400;
          setTimeout(advanceBar, delay);
        } else {
          // Bar complete — fade out
          setTimeout(() => {
            bar.classList.add('loaded');
          }, 300);
        }
      };

      // Start progress animation
      setTimeout(advanceBar, 100);
    }

    // Remove spinner when page is fully loaded
    const hideLoader = () => {
      if (loader) {
        loader.classList.add('loaded');
        // Remove from DOM after transition
        setTimeout(() => {
          if (loader.parentNode) loader.parentNode.removeChild(loader);
        }, 500);
      }
      if (bar) {
        bar.style.width = '100%';
        setTimeout(() => {
          bar.classList.add('loaded');
          setTimeout(() => {
            if (bar.parentNode) bar.parentNode.removeChild(bar);
          }, 500);
        }, 200);
      }
    };

    // Hide on window load (all resources loaded)
    if (document.readyState === 'complete') {
      hideLoader();
    } else {
      window.addEventListener('load', hideLoader);
    }

    // Fallback: hide after 3 seconds regardless
    setTimeout(hideLoader, 3000);
  };

  // ==========================================================
  // 9. COUNTER ANIMATIONS
  // ==========================================================

  /**
   * Animates numeric values from 0 to their final value when
   * they scroll into view. Uses requestAnimationFrame for smooth
   * 60fps counting with configurable duration.
   */
  const initCounterAnimations = () => {
    const counters = document.querySelectorAll('[data-count]');
    if (!counters.length) return;

    if (prefersReducedMotion) {
      // Skip animation, show final values immediately
      counters.forEach((el) => {
        el.setAttribute('data-counted', 'true');
      });
      return;
    }

    const animateCounter = (el) => {
      if (el.getAttribute('data-counted')) return; // Already counted

      const target = parseInt(el.getAttribute('data-count'), 10);
      const prefix = el.getAttribute('data-prefix') || '';
      const suffix = el.getAttribute('data-suffix') || '';
      const duration = 800; // ms
      const startTime = performance.now();

      el.setAttribute('data-counted', 'true');
      el.classList.add('counting');

      /** Update the counter display at each animation frame */
      const update = (currentTime) => {
        const elapsed = currentTime - startTime;
        const progress = Math.min(elapsed / duration, 1);

        // Ease-out cubic for natural deceleration
        const easedProgress = 1 - Math.pow(1 - progress, 3);
        const currentValue = Math.round(easedProgress * target);

        // Format number with commas for values > 999
        const formatted = currentValue >= 1000
          ? currentValue.toLocaleString()
          : currentValue;

        // Build the display string preserving the unit span
        const unitSpan = el.querySelector('.metric-unit, .impact-unit');
        const unitText = unitSpan ? unitSpan.outerHTML : '';

        if (unitSpan) {
          el.innerHTML = `${prefix}${formatted}${unitText}`;
        } else {
          el.textContent = `${prefix}${formatted}${suffix}`;
        }

        if (progress < 1) {
          requestAnimationFrame(update);
        } else {
          // Animation complete — restore original HTML with final value
          el.classList.remove('counting');
          el.classList.add('counted');
          // Restore original content from the DOM (it was set in HTML)
          // The final value is already correct since progress === 1
        }
      };

      requestAnimationFrame(update);
    };

    // Observe counters and trigger animation when visible
    const counterObserver = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            // Small delay for visual cascade effect
            const delay = parseFloat(
              getComputedStyle(entry.target.closest('.reveal-item') || entry.target)
                .getPropertyValue('--reveal-delay') || '0'
            );
            setTimeout(() => animateCounter(entry.target), delay + 200);
            counterObserver.unobserve(entry.target);
          }
        });
      },
      {
        rootMargin: '50px 0px',
        threshold: 0.5,
      }
    );

    counters.forEach((counter) => counterObserver.observe(counter));
  };

  // ==========================================================
  // INITIALIZATION
  // ==========================================================

  /**
   * Master initialization function — called when DOM is ready.
   * Each sub-init is independent and checks for element existence.
   */
  const init = () => {
    try {
      initLoader();
      initMobileNav();
      initScrollReveal();
      initCounterAnimations();
      initCharts();
      initCarousel();
      initCopyButton();
      initSmoothScroll();
      initActiveNavHighlight();
    } catch (err) {
      console.error('AWS Cloud Sentinel JS init error:', err);
    }
  };

  // Run when DOM is fully parsed
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', init);
  } else {
    init();
  }
})();