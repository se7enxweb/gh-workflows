<?php

declare(strict_types=1);

namespace Netgen\Bundle\SiteBundle\Controller\InfoCollection;

use Netgen\Bundle\EzPlatformSiteApiBundle\View\ContentView;
use Netgen\Bundle\SiteBundle\Controller\Controller;
use Netgen\Bundle\SiteBundle\InfoCollection\HoneypotType;
use Netgen\Bundle\SiteBundle\InfoCollection\RefererResolver;
use Netgen\EzPlatformSiteApi\API\Values\Content;
use Netgen\EzPlatformSiteApi\API\Values\Location;
use Netgen\InformationCollection\API\Events;
use Netgen\InformationCollection\API\Service\CaptchaService;
use Netgen\InformationCollection\API\Value\Event\InformationCollected;
use Netgen\InformationCollection\Handler;
use Psr\Log\LoggerInterface;
use Psr\Log\NullLogger;
use RuntimeException;
use Symfony\Component\Form\FormError;
use Symfony\Component\Form\FormInterface;
use Symfony\Component\HttpFoundation\Request;
use Symfony\Component\HttpFoundation\RequestStack;
use Symfony\Component\HttpKernel\Exception\NotFoundHttpException;
use Symfony\Contracts\EventDispatcher\EventDispatcherInterface;

use function trim;

/**
 * Handles the forms of content that collects information. It has no route of its own: the settings of a content view
 * name it as the controller, and it reads the data from the main request.
 */
final class ProxyFormHandler extends Controller
{
    /**
     * @var \Symfony\Component\HttpFoundation\RequestStack
     */
    private $requestStack;

    /**
     * @var \Netgen\InformationCollection\API\Service\CaptchaService
     */
    private $captchaService;

    /**
     * @var \Netgen\InformationCollection\Handler
     */
    private $handler;

    /**
     * @var \Symfony\Contracts\EventDispatcher\EventDispatcherInterface
     */
    private $eventDispatcher;

    /**
     * @var \Netgen\Bundle\SiteBundle\InfoCollection\RefererResolver
     */
    private $refererResolver;

    /**
     * @var \Psr\Log\LoggerInterface
     */
    private $logger;

    public function __construct(
        RequestStack $requestStack,
        CaptchaService $captchaService,
        Handler $handler,
        EventDispatcherInterface $eventDispatcher,
        RefererResolver $refererResolver,
        ?LoggerInterface $logger = null
    ) {
        $this->requestStack = $requestStack;
        $this->captchaService = $captchaService;
        $this->handler = $handler;
        $this->eventDispatcher = $eventDispatcher;
        $this->refererResolver = $refererResolver;
        $this->logger = $logger ?? new NullLogger();
    }

    public function __invoke(ContentView $view): ContentView
    {
        $request = $this->requestStack->getMainRequest();
        if ($request === null) {
            throw new RuntimeException('A form can only be shown while a request is handled.');
        }

        $location = $view->getSiteLocation();
        if ($location === null) {
            throw new NotFoundHttpException('The form has no location.');
        }

        $refererLocationId = $view->hasParameter('refererLocationId') ? $view->getParameter('refererLocationId') : null;

        $view->addParameters(
            $this->collectInformation($view->getSiteContent(), $location, $request) + [
                'referer' => $this->refererResolver->getReferer(
                    $refererLocationId !== null ? (int) $refererLocationId : null
                ),
            ]
        );

        $view->setCacheEnabled(false);

        return $view;
    }

    /**
     * @return array<string, mixed>
     */
    private function collectInformation(Content $content, Location $location, Request $request): array
    {
        $form = $this->handler->getForm($content->innerContent, $location->innerLocation);
        $honeypot = $this->addHoneypot($form, $content);
        $captcha = $this->captchaService->getCaptcha($location->innerLocation);

        $form->handleRequest($request);

        $isCollected = false;

        if ($form->isSubmitted()) {
            if (!$captcha->isValid($request)) {
                $this->logger->notice('A form was not accepted: the captcha is not valid.', ['content' => $content->id]);
                $form->addError(new FormError('Captcha failed'));
            }

            if ($form->isValid()) {
                // The sender of a filled honeypot gets the normal answer, but nothing is stored or sent
                if (!$this->isHoneypotFilled($form, $honeypot)) {
                    $this->eventDispatcher->dispatch(
                        new InformationCollected($form->getData(), [], ['form' => $form]),
                        Events::INFORMATION_COLLECTED
                    );
                }

                $isCollected = true;
            }
        }

        return [
            'is_collected' => $isCollected,
            'form' => $form->createView(),
        ];
    }

    /**
     * Adds the field that the form's content names as its honeypot, and returns the name of the field.
     */
    private function addHoneypot(FormInterface $form, Content $content): ?string
    {
        $name = $this->getText($content, 'honeypot_field_name');
        if ($name === '' || $form->has($name)) {
            return null;
        }

        $form->add(
            $name,
            HoneypotType::class,
            [
                'mapped' => false,
                'required' => false,
                'label' => $this->getText($content, 'honeypot_field_label'),
            ]
        );

        return $name;
    }

    private function isHoneypotFilled(FormInterface $form, ?string $honeypot): bool
    {
        if ($honeypot === null) {
            return false;
        }

        $value = $form->get($honeypot)->get('value')->getData();

        return $value !== null && (string) $value !== '';
    }

    private function getText(Content $content, string $identifier): string
    {
        return $content->hasField($identifier) ? trim((string) $content->getFieldValue($identifier)) : '';
    }
}
